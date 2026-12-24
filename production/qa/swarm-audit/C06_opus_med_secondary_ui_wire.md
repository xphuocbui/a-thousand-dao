# C06: secondary windows, overlays, components and command-wire audit

Auditor: Claude Opus 5.6 (medium). Date: 2026-12-24. HEAD at start: `57d19570b`.

**Result: 4 P0, 37 P1.** Tags and field names are clean. The defects are in the string values (`op`, `action`, mode, ids) and in the meaning of numeric fields, which TypeScript cannot check.

## Method and limits

- All 95 dispatch sites in scope (87 `dispatchWindowCommand`, 8 `postCommand`) were extracted and compared with their Rust handlers by reading.
- **Everything here comes from static reading.** No build, test or running game was used, so no finding has been reproduced at run time.
- `/assets/...` literals and the resolver tables were checked against `assets/` on disk with Python (case-sensitive for literals).
- The v1 comparison covers tab constants and emitted action ids. It is not a screen-by-screen review of content.
- The brief names `sim-api/src/commands*.rs` and `host_dispatch.rs`. The real files are `sim-api/src/command.rs` and `sim-session/src/host_commands.rs` → `actions/*.rs`. `host_dispatch.rs` serves views only.

Path prefixes: **UI** = `v2/apps/web/src/ui/`, **S** = `v2/crates/sim-session/src/`.

## P0

### W-41: Normal play never shows the player an event
- A search of every crate finds only two sources that set `session.pending_event`: the follow-up stage of an event already being answered (`S actions/story.rs:169`), and God Mode (`S god_mode/ops_world.rs:99`). `story.rs:84` only restores the old value after an error. A save can also carry one in.
- The ticker only reads it (`S ticker/helpers.rs:772`). So no season turn, travel or exploration can start a player event.
- Mercy and perk offers are set only while resolving an event (`S actions/story.rs:90, 95`), so they are cut off as well.
- Effect: `EventDialogueModal` and `PerkPickerOverlay` have nothing to show in a normal game. W-01, W-02 and W-32 become visible once this is fixed.
- Fix: after the season's event pick, materialise the player's event into `session.pending_event` and stop the multi-season run. Add a test that plays N seasons from a new game and sees at least one event.

### W-01: Every event choice resolves as the first option
- `S views/lifecycle.rs:511` sends `choice_id = json "id"`, or `c{i}` when there is none. `EventChoice` (`v2/crates/sim-story/src/events/stories.rs:212`) has no `id`. God-mode events also use `c{i}` (`S god_mode/ops_world.rs:58`); its fallback event uses `accept`/`refuse`, which do not match the labels either.
- `UI overlays/EventDialogueModal.tsx:373` sends that id back.
- `S actions/story.rs:273-293` `match_choice_index` accepts `N`, `choice_N` or the exact label. Anything else returns `0`.
- Effect: the player picks option 3 and gets option 1, with a success message.
- The Rust test passes `choice_id: "0"` (`v2/crates/sim-session/tests/wave7a2_story_quests_prose.rs:226`), so it misses this.
- Fix: emit `choice_{i}` in the view and in `pending_event_json`. Make `match_choice_index` return `Option<usize>` and answer `unknown_choice` on `None`. Test the view's own id for option 1 and above.
- Same view: it reads `"disabled"`, but the struct serialises `locked`, so locked choices are clickable. Map `locked` to `disabled`.

### W-02: Perk offers can never be claimed
- A pending entry is `PerkOffer { offer_id, root_id, options: Vec<String> }` (`v2/crates/sim-story/src/events/resolver.rs:43`). The view (`S views/lifecycle.rs:555`) reads `id/title/rarity/summary` from it, so it shows one card per offer with `perk_id = "perk_0"`.
- `UI overlays/EventDialogueModal.tsx:496` and `UI overlays/PerkPickerOverlay.tsx:118` send `perk_0`. `commit_perk` checks `options` and returns `perk_not_offered` (`resolver.rs:312`).
- Fix: in the view, expand `pending_perk_offer[0].options` into one `PerkOfferDto` per real perk id, with name, rarity and summary from GameData.

### W-03: Saves disappear after a reload, then get overwritten
- Slots are listed from the Rust in-memory registry and `MEMORY_SLOT_STORE` (`UI overlays/game_menu_storage.ts:14`). Both are empty after a reload. Nothing enumerates the OPFS directory, so stored saves are never listed.
- `UI overlays/GameMenuOverlay.tsx:132` starts `slotCounter` at `MEMORY_SLOT_STORE.size + 1`, which is 1 after a reload. "Save New Slot" then writes `slot_1` over the old file with no warning.
- `writeOpfsSlot` (`game_menu_storage.ts:17-32`) swallows every error, and the menu still says "Saved".
- `v2/apps/desktop/src` has no slot storage of its own.
- Fix: store metadata beside each file, list the directory when the menu opens, choose the first unused id, and return a success flag from `writeOpfsSlot`.
- Also: the local slot's year and season come from `query.data.slots[0]`, not the current date (`GameMenuOverlay.tsx:146-167`).

## P1: commands that fail, do the wrong thing, or do nothing

### Abode
| ID | Where | Defect | Fix |
|---|---|---|---|
| W-04 | `UI windows/abode/route.tsx:213-218`; `S actions/abode_beasts.rs:57, 340` | "Take Residence" sends `seasons: null`. Rust reads it as the grade, gets 0, and returns `invalid_residence_grade`. | Send the chosen grade 1-4, ideally in its own field. |
| W-05 | `UI windows/abode/AbodePlotsSection.tsx:169-176`, `AbodeWorksSection.tsx:243-250`; `S actions/abode_beasts.rs:58, 356` | Both retreat buttons send `abode_sleep`. That op handles a dormant work and ignores `seasons`. No time passes. | Send `run_turn_verb` `closed_door` with `count = N`, or `retreat_until_ripe`. |
| W-06 | `UI windows/abode/route.tsx:267`; `S actions/abode_beasts.rs:292-312` | "Inspect Grounds" sends `open_abode`, which burns 100 LT and sets the abode grade to at least 1. | Make it navigation only, or relabel it with the cost and a confirmation. |
| W-07 | `UI windows/abode/AbodePlotsSection.tsx:290`; `S actions/economy.rs:546-578` | Planting ignores the plot index and always appends a plot, free and with no cap. | Pass the index, reject occupied or out-of-range plots, and enforce the plot count. |
| W-08 | `UI windows/abode/AbodePlotsSection.tsx:311-325`; `S actions/abode_beasts.rs:545` | "Harvest & Replant" works on unripe plots and destroys the growing crop. | Disable it unless ripe or empty; return `not_mature` in Rust. |
| W-09 | `UI windows/abode/AbodePlotsSection.tsx:144`; `S actions/abode_beasts.rs:534` | The op expects a **recipe** id (as v1 does, `src/debug_terminal/terminal_app.gd:638`), but the UI sends a herb id. Rust then checks `combat_items`, which holds none of the 28 herbs or 35 recipes, so it always returns `no_recipe`. Even on success it only stores the plan and plants nothing. | Send a recipe id from a recipe picker; validate against `items_recipes`; plant the plots. |
| W-10 | `UI windows/abode/AbodeWorksSection.tsx:105-108, 172`; `S actions/abode_beasts.rs:383-410, 521` | "Upgrade" re-sends the build op. It charges again and adds a duplicate work. | Add a real upgrade op, or remove the button. |

### Beasts and insects
| ID | Where | Defect | Fix |
|---|---|---|---|
| W-11 | `UI windows/beasts/route.tsx:183`; `S actions/economy.rs:658-681` | The deploy toggle writes `extras["active_in_combat"]`. The view and the fight compiler read the typed field (`v2/crates/sim-data/src/records_entities.rs:482`). It reports success and changes nothing. | `b.active_in_combat = Some(active)`. |
| W-12 | `UI windows/beasts/BeastsTab.tsx:257`; `S actions/abode_beasts.rs:213-216` | `breed_beasts` is not a Rust op: `unknown_beast_colony_op`. | Implement it, or remove the button. |
| W-13 | `UI windows/beasts/InsectsTab.tsx:179`; `S actions/abode_beasts.rs:83, 213-216` | `hatch_colony` is not a Rust op. The real one is `hatch_insect`, which needs a brood **item** id. | List brood items and send `hatch_insect`. |
| W-14 | `UI windows/beasts/BeastsTab.tsx:236`; `S actions/abode_beasts.rs:82` | `hatch_beast` gets the beast's person id; Rust needs an egg item id. Eggs are not listed in this window. | Add an egg list and send the item id. |
| W-15 | `UI windows/beasts/InsectsTab.tsx:160`; `S actions/abode_beasts.rs:130-140` | Swarm deploy sends `value_bool`; Rust reads only `value_i32`, so it always sets `deployed = false`. | Send a count, or read the bool in Rust. |
| W-16 | `UI windows/beasts/InsectsTab.tsx:23, 147`; `S actions/abode_beasts.rs:39, 157-161` | The UI offers `breed, harvest, deploy, rest`. Rust accepts `breed, dormant, harvest, guard, combat`. "Deploy" and "rest" return `invalid_mode`; three real modes are missing. | Use the Rust list. |

### Auction and barter
| ID | Where | Defect | Fix |
|---|---|---|---|
| W-17 | `UI windows/auction/AuctionLiveStage.tsx:270-273`; `S actions/world_misc.rs:41-43` | Jump bid sends an LT amount. Rust reads a fraction clamped to 0.05-1.0, so every jump is +100%. | Send the fraction. v1 offers `0.15` and `0.30` (`src/ui/windows/auction_house.gd:1396, 1412`). |
| W-18 | `UI windows/auction/AuctionLiveStage.tsx:225-273`; `S actions/economy.rs:148, 172` | The lot id is ignored. Bid or Pass on any row acts on the live lot, so the player can buy the wrong item. | Reject a non-live `lot_id` in Rust; enable only the live row. |
| W-19 | `S views/craft_abode.rs:181-247`; `v2/crates/sim-world/src/auctions/bidding.rs:434-435` | Bids are stored in `live_state`, but the view reads them from the lot, so High Bid and Leader never update. Lots are returned only for the first auction, yet show under any selected one. The watch star reads `lot.watched`, which nothing writes. | Read `live_state` for the live lot; add an `auction_id` view parameter; read `watched_targets`. |
| W-20 | `UI windows/barter/route.tsx:293-296`; `S actions/world_misc.rs:64-85` | "Tier-1 Offer" sends an item id where Rust expects a person: `invalid_npc`. It also sends a price where Rust expects a quantity at 10 LT each. | `lot_id: null` (the partner is already in `auction_id`) and `bid_lt` = quantity. Fix both together, or the player is charged 10 times over. |
| W-21 | `UI windows/barter/route.tsx:43, 75, 195-205`; `S views/craft_abode.rs:542-587` | The view takes no partner, so choosing another still shows the first partner's name and items. Partners are the first 20 living people, not people nearby. | Add `partner_id` to the view request; filter by location. |

### Refining and talismans
| ID | Where | Defect | Fix |
|---|---|---|---|
| W-22 | `UI windows/refining/RefiningRecipesTab.tsx:86-92`, `RefiningKilnAndNamedTab.tsx:108-114`; `S actions/refining.rs:240-252` | Custom Forge sends `recipes[0].recipe_id`, but Rust needs an artifact base such as `phi_kiem`: `unknown_base`. The custom name is dropped by the dispatcher. | Add a base picker from `items_artifacts.bases`; pass `extra_key` through. |
| W-23 | `UI windows/refining/RefiningRecipesTab.tsx:231-237`; `S actions/refining.rs:102, 659` | "Learn" sends `item_id: null`: always `not_owned`. | Send the owned scroll's item id. |
| W-24 | `UI windows/refining/RefiningItemsTab.tsx:129-135`; `S actions/refining.rs:534` | "Reattune" sends `extra_key: null`: always `unknown_art`. | Add an art picker. |
| W-25 | `UI windows/refining/RefiningKilnAndNamedTab.tsx:159-165`; `S actions/refining.rs:103, 779` | The multi-season job sends `recipes[0]` as its kind, so `seal_phu_bao` can never start. | Send the real job kind. |
| W-26 | `UI windows/talismans/TalismanArsenalTab.tsx:143-146`; `S actions/refining.rs:611` | "Study" sends `item_id: null`: always `not_owned`. | Send the owned scroll's item id. |
| W-27 | `UI windows/talismans/TalismanArsenalTab.tsx:233-235`; `S actions/refining.rs:720-732` | The utility toggle sends `pattern_id: null`, but Rust reads that field as the context: always `unknown_utility_context`. | Send the context; read the stored state in the view. |

### World, story and lifecycle
| ID | Where | Defect | Fix |
|---|---|---|---|
| W-28 | `UI windows/quests/route.tsx:76-81`; `S actions/world_misc.rs:738` | "Ask for Work" sends no person: always `person_not_found`. | Pick someone nearby and send their id. |
| W-29 | `UI windows/tribulation/route.tsx:472`; `S views/lifecycle.rs:355`, `S actions/turn_cult.rs:533, 660-675` | The view lists rewards from the whole boss pool. The real choices come only from the bosses drawn for that trial, so a pick can return `invalid_reward`. | When a reward is pending, build the list from `pending_tribulation_reward.choices`. |
| W-30 | `UI windows/provinces/route.tsx:320`; `S actions/abode_beasts.rs:413-477` | "Fund building" ignores the viewed province and builds where the player stands. With no province there, the LT is burned and nothing is built, but it reports success. | Use `place_id`; check the province before charging. |
| W-31 | `UI overlays/MapContextMenu.tsx:121-127`; `S actions/world_misc.rs:493-508` | The map's "Travel / Blink" only sends `blink`: `no_blink_mark` without a mark. With one, a province id reports success but does not move the player. The mark is never used up. | Send `run_turn_verb` `travel`; make blink a separate item. Reject bad targets and consume the mark. |
| W-32 | `S views/lifecycle.rs:531-546`, `S actions/story.rs:295-336` | Mercy reads fields that `MercyChoice` lacks, so it always says "Defeated Foe". `rob` and `execute` behave the same: both only refuse mercy. A failed choice still clears the decision. | Resolve the name from `npc_id`; implement or remove the two verbs; clear only on success. |
| W-33 | `UI windows/succession/route.tsx:258, 278`; `S actions/story.rs:611` | While the character is alive, both succession buttons always return `life_not_over`. "Default Rebirth" sends a null heir, which Rust fills with the eldest child or any living person, so it is not a rebirth. v1 has a separate `succeed_rebirth` action (`src/ui/windows/succession_screen.gd:490`). | Disable them until `post_death`; add a real rebirth path or rename the button. |

### God mode and storyteller
| ID | Where | Defect | Fix |
|---|---|---|---|
| W-34 | `UI overlays/GodModeDrawer.tsx:138`; `S god_mode/ops_world.rs:347-359`, `S god_mode/ops_npc.rs:336` | Every op sends `flag: true`. For `shift_land_qi` that means *reset*, so any amount sets the place to 1.0. For `edit_trait` it means *add*, so the "Toggle" can never remove a trait. | Send `flag: null` by default; add explicit Reset and Add/Remove controls. |
| W-35 | `UI overlays/god_mode_catalog.ts:73-81`; `S god_mode/ops_npc.rs:157-163` | The "Transfer Artifact" hint says target = item, secondary = receiver. Rust wants the reverse, so following the hint fails. `edit_tie`, `trigger_world_cycle` and `edit_sect_politics` need exact tokens in the text box that the UI never lists. | Correct the hint; add dropdowns from `VALID_TIE_KINDS`, `VALID_CYCLE_IDS` and `VALID_SECT_POLITICS_ACTIONS`. |
| W-36 | `S actions/observer.rs:11-19`, `S views/lifecycle.rs:176-190`, `UI overlays/ObserverJournalOverlay.tsx:47-51` | Storyteller presets have no effect: across all crates, the preset and its overrides are only stored and shown, never read by a simulation rule. The id lists also disagree. The data has `standard, peaceful_dao, turbulent_jianghu, cataclysmic_chaos`; Rust accepts seven ids, of which only `turbulent_jianghu` matches; New Game shows the auto-pause presets `story, quiet, everything`. | Use `observer_mode.json` `storyteller_rules.presets` everywhere, and apply its multipliers in the ticker. |

## P1: invented data shown as real

| ID | Where | Defect | Fix |
|---|---|---|---|
| W-37 | `UI windows/economy/economy_helpers.ts:73-135` | The "Historical Trends" chart is made from `Math.sin`/`Math.cos` around today's value. Years are fixed at 190-201, with invented eras "Quiet Era" and "Trade Surge". | Record seasonal history in the simulation and chart it. Until then, hide the tab. |
| W-38 | `UI windows/world_legends/world_legends_helpers.ts:76-122` | The Chronicle chart is invented the same way. | As W-37. |
| W-39 | `UI windows/world_legends/world_legends_helpers.ts:60-73`, `UI windows/succession/succession_helpers.ts:19-29` | "Legendary Relics" shows six fixed relics in every world. The heirloom preview shows four fixed items the player may not own. | Build both from world and inventory data. |

## P1: localisation

### W-40: Choosing Chinese shows English
- `UI components/panel_styles.ts:38` `uiText(lang, en, vi)` returns English for anything but `vi`. There are 876 lines calling it across the UI, while `UI settings/SettingsModal.tsx:69` offers 简体中文 (marked beta).
- Fix: route `uiText` through the PO catalogue, or remove Chinese from the menu until it works.

## P2

- **Retire Peacefully:** `UI overlays/GameMenuOverlay.tsx:513` and `UI windows/succession/route.tsx:298` always send `true`, which returns `not_at_pinnacle` below realm 4. Nothing in the UI sends `false`, the post-death ending.
- **Explore ignores its target** (`S host_commands.rs:168`). "Explore" in Provinces and the Places Atlas explores the player's current location.
- **Great projects:** the Places Atlas sends `place_id` when there is no project (`UI overlays/PlacesPanelOverlay.tsx:169`), giving `missing_place`. Disable the buttons there.
- **Pawn** always uses market `mk:s1` (`UI windows/inventory/route.tsx:115`), wherever the player is.
- **Quest board** lists offers from every board, but accepting searches only the current place.
- **Plot timer:** `S views/craft_abode.rs:69` multiplies by 4 a value already in seasons, so it shows four times the real wait.
- **Character Finder:** watched stars start empty on each open (`UI windows/character_finder/route.tsx:60`), so the Watched filter misses existing watches.
- **Inventory:** Equip and Use appear on every item, though Rust equips only `kind == "artifact"`.
- **Item icons:** 732 PNGs in `assets/icons/items` are missing from `ITEM_FILE_SET`, including 731 `named_*` icons, so named items get a generic icon.
- **Icons from instance ids:** RefiningItemsTab, BarterSideColumn and TalismanGuardsTab resolve icons from ids like `i123`, not the template.
- **Dead title keys:** all 24 window `titleKey` values are absent from the PO files. Nothing renders them today, so this is dead metadata.
- **Raw ids and enum text** appear untranslated in several places, including mercy options, barter partner options and quest `board_id`.
- **Attempt Breakthrough** always sends no pill and `use_talisman: true`, with no choice offered.

## v1 parity gaps

Based on tab constants and emitted actions. Content inside matching tabs was not compared.

| Window | v1 | v2 | Missing in v2 |
|---|---|---|---|
| Economy | goods, markets, arbitrage, auctions, wonders (`economy_window.gd:18`) | overview, goods, sects, markets, trends | Arbitrage, auctions and wonders tabs |
| World Legends | eras, wars, dynasties, artifacts, arcs, ledger (`world_legends_window.gd:34`) | eras, wars, relics, immortals | Dynasties, arcs and ledger tabs; watch-arc action |
| Quests | journal, offers, board, stories (`quests_window.gd:18-22`) | active, available, completed | Stories tab; separate personal offers |
| Provinces | overview, places, economy, works, modifiers (`province_window.gd:13`) | overview, places, buildings, projects, modifiers | Economy section; great-project access toggle |
| Refining | forge, blueprints, upgrade, natal (`refining_window.gd:22-25`) | recipes, alchemy, items, kiln | No base picker for the forge (W-22) |
| Talismans | draw, patterns, seal (`talisman_screen.gd:22-24`) | draw, arsenal, guards | No way to start a Phù Bảo seal (W-25) |
| Inventory | 11 item categories, including eggs and broods | Fewer categories | Egg and brood categories; blueprint and pattern learning from the item |
| News | world, sects, cast, personal | 7 categories | Personal filter; links to the war lens, wonders and tournament |
| Relationships | Includes adopt-as-child, co-residence, sworn help, errands, pinning | Tie filters and interaction verbs | Adopt-as-child and disciple errands |
| Tribulation | `attempt_ascension` (`tribulation_screen.gd:1970`) | None | The ascension action, in both the UI and the Rust commands |

Beasts and Barter have matching top-level tabs or tiers. Codex, Rankings, Character Finder and Abode gave too little tab data to compare.

- **Great projects:** v1 has `start_great_project_work`, `toggle_great_project_access` and `commission_own_great_project`. None appears in the v2 UI, and `great_project_action` accepts only pledge, fund, repair and name.
- **Commands never sent by the v2 web client:** `set_retreat_wake_prefs`, `possess_npc`, `meditate_heart_demon`, `set_cong_phap_slot`, `atone_sect_expulsion`, `sect_diplomacy`, `challenge_sect_head`, `claim_sect_succession`, `sect_buy_item`, `sect_learn_manual`, `dispatch_disciple_errand`, `set_frontend_block`.

## Checked and clean

- **Command tags and field names:** no mismatch at any of the 95 sites.
- **Quest and tie verbs:** `accept`, `deliver`, `abandon`, `gift` and `spar` all exist in Rust. Gift sends no amount, so it always gives 10 LT.
- **Asset URLs:** no broken literal; the only misses are wildcards in comments. Every entry in the item, trade-good, insect, beast, building, tie, banner, element, great-project, place, realm-frame and tribulation tables exists on disk.
- **`<PlaceholderArt>`:** defined and exported, but not rendered anywhere in the UI tree.
- **Encoding:** no U+FFFD, byte-order mark or common mojibake pattern found.
- **God-mode ops:** all 25 UI ops exist in Rust.

## Suggested order

1. W-41, W-01 and W-02 together, then W-03. The first restores player events, and the next two make them answerable. W-03 destroys player saves.
2. Wrong results that report success: W-05 to W-08, W-10, W-11, W-15, W-17, W-18, W-30, W-34.
3. Buttons that always fail: W-04, W-09, W-12 to W-14, W-16, W-20, W-22 to W-28, W-31, W-33.
4. Add one contract test that sends every `op`, `action` and mode string used by the UI to a sandbox host, and fails on any `unknown_*` or `invalid_mode` reply. It would catch W-12, W-13, W-16, W-22 and W-27.
