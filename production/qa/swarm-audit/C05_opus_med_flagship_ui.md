# C05: Flagship UI, v1 vs v2 (Character, Đạo Đồ, Combat, Sect, Market, Wiki)

- **Reviewer:** Claude Opus 5.6 (medium), independent adversarial pass, read-only
- **Date:** 2026-12-24, at commit `57d19570b`
- **Result:** 2 P0, 21 P1, plus P2 and speculative items below

## How this was checked

- **Sheets:** all six `production/qa/evidence/v1-vs-v2/*_v1_vs_v2.png`.
- **Code:** v2 React for the six windows, the Rust views and actions behind them, and the matching v1 GDScript.
- **Live run [LIVE]:** the built app (`v2/apps/web/dist`, built 2026-12-24 13:04, about 10 min before the commit) in headless Chromium at 1280×720 with the Y200 fixture. It was served from a temp folder, so nothing in the repo changed.
- **Tags:** [LIVE] = seen happening. [SHEET] = visible in a contact sheet. [CODE] = read in code, not exercised.
- **Severity:** P0 = core function does not work, or irreversible harm from a normal click. P1 = wrong information, broken control or lost v1 feature. P2 = polish.
- **Paths:** v2 UI paths are under `v2/apps/web/src/ui/windows/`, Rust under `v2/crates/`, v1 under `../my-game-oracle/src/`.
- **Not like for like:** v1 sheets are seed 7, year 1200; v2 sheets are the Y200 fixture, year 1202. Differences in values alone (864 vs 844 members, say) are not reported.

## P0

### P0-1 Market: buying and selling ordinary goods fails [LIVE]
- **Seen:** Buy on the default selection, Linh Tuyền Thủy (13 LT, 30 LT in purse), returned `invalid_command: good 'linh_tuyen_thuy' not_for_sale`. Balance stayed 30 LT. Sell on the first of 4 inventory rows returned `good 'i15804' not_for_sale`.
- **Cause:** the view lists goods inside each class pool (`sim-session/src/views/world.rs:514-536`), but the command only accepts class keys such as `special1` or `herb1` (`sim-session/src/actions/economy.rs:31-41`). The UI sends the good id (`market/route.tsx:177`) or the item template/id (`market/route.tsx:411`).
- **Relaxing the id check alone would make it worse [CODE]:** `bulk_buy` takes stones and never grants an item; `bulk_sell` pays stones and never checks for or removes an item (`sim-world/src/economy/market_ops.rs:80-223`). Both also use a fixed base value of 10 for every good (`economy.rs:43-44`), not the price shown.
- **Fix:** map good to class, price from the good's own base value, and move the item in the same step. Add a test that checks stones and inventory together.

### P0-2 Sect: one click on "Leave" gets the player expelled [LIVE]
- **Seen:** Join, then Leave: `left s1`, with no confirmation. Join again: `must atone expulsion first`.
- **Cause:** `leave_sect_cmd` passes `false` for `amicable` (`sim-session/src/actions/sects.rs:42`), so every departure is a desertion: −40 standing, capped at −30, and `expelled_from_sect = true` (`sim-world/src/sects/members.rs:177-184`). The button is unguarded (`sect/route.tsx:270-279`).
- **v1:** two separate, confirmed choices, "Leave on good terms" and "Desert", each previewing the standing change (`ui/windows/sect_window.gd:2421-2455`). Good terms costs no standing (`gameplay/sects/sect_members.gd:842-866`).
- **Test note:** the fixture was given `pending_event: null` for this run. See P1-10 for why.

## P1

### Shared
**P1-1 Hover cards on names stick on "Loading..." and cannot be read [LIVE].** Hovering the sect head's name opened a card showing the raw id `p1` and "Loading..." in cream text on cream paper. Only this one name was tried. It had not loaded after 3 s, stayed open when another window opened, was still there more than 12 s later, and covered the Join Sect button. Code: `../components/WindowTooltipPortal.tsx:51-67`. Root cause not traced.

### Character
**P1-2 Cultivation progress is wrong, and disagrees with the HUD [SHEET, CODE].**

| Source | Level 2, tu vi 44.6 |
|---|---|
| Character sheet | 44.6 / 57 (78%) |
| HUD on the same screen | 43% |
| v1 formula on the shipped data | 44.6 / 49.5 (**90%**) |

The sheet uses an invented curve, `39 × 1.45^(level−1)` (`character/CharacterOverviewTab.tsx:145`). The HUD ignores `climb_growth` and takes a remainder (`../hud/hud_format.ts:123-133`). v1: `gameplay/cultivation/ladder.gd:79-97`; tu vi is per level, reduced by each level's cost (`cultivation_rules.gd:147`). The 90% is calculated from that, not read off a v1 screen. The "+6.78 a season" rate and "~2 seasons" are invented too (`:144,148`).

**P1-3 Vitals are invented [SHEET, CODE].** Health, Linh lực and Thần thức are `400 / 56 / 68 ×` guesses, and Health always reads full (`CharacterOverviewTab.tsx:151-159,177`). The sheet says 400 Health; the fight engine gives the same character **601** (combat sheet). "Vitality" is only the share of lifespan left.

**P1-4 "Formation Board" and "Edit" open a fight instead [LIVE].** The button opened the arena on its fight tab, with no editor. It passes section `"formation"` (`character/CharacterTabs.tsx:175,337`), but `FightScreen` ignores its props and always starts on `"fight"` (`fight/FightScreen.tsx:142,155`).

**P1-5 "Challenge Duel" never opens the fight [CODE, LIVE].** The command runs a practice fight with fixed seed `20261224` and does nothing with the result (`character/CharacterInteractTab.tsx:117,176-183`). Live, no fight screen had opened 12 s after the click. v1 opens the fight screen (`ui/greybox/map_screen.gd:6977-6989`). No status line showed either, but the stuck hover card (P1-1) was open at the time, so do not rely on that part.

**P1-6 "Ascend to Observer View" opens World Legends [CODE].** `character/route.tsx:229,248`. A `set_observer_mode` command exists elsewhere in the UI.

### Sect
**P1-7 Join ignores v1's rules [LIVE].** The player joined sect s1 from elsewhere, then joined s2 while still a member of s1. v2 checks only active status, expulsion and hostile standing (`sim-world/src/sects/members.rs:116-154`). v1 also requires being at the seat, having no sect, a realm floor, the sect's own recruit line and admission by root (`gameplay/sects/sect_members.gd:652-671`). The window itself says "Sects recruit only at their seat". The double join also skips removal from s1's member list [CODE].

**P1-8 A sect member is told "You belong to no sect" [LIVE].** After joining s1, viewing Tùng Đào Cung showed that text and a Join button. `player_is_member` means "member of the sect being viewed" (`sim-session/src/views/world.rs:177`), but the UI reads it as "in any sect" (`sect/route.tsx:186-188,259`).

**P1-9 "Visit the seat..." does not travel [LIVE].** It only switches the sect shown (`sect/SectGreatList.tsx:182`). v1 sends `travel_place` (`ui/windows/sect_window.gd:2579`).

**P1-10 On imported v1 saves, Leave is always refused [LIVE].** It returned `event_waiting` with no event on screen. v1 stores "no event" as `{}`, and v2 treats anything but `null` as an event (`actions/sects.rs:33`). The same check guards breakthrough, heart-demon meditation and claiming an abode (`actions/turn_cult.rs:360,611`, `actions/economy.rs:297`) [CODE]. End Turn advanced normally on the same save even though `host_commands.rs:161` has the same check; that is unexplained. Normalise `{}` to `null` on import.

**P1-11 v1 sect features not found anywhere in the v2 UI [CODE].** Beast hall (`sect_window.gd:2269`), enforcement hall (2961), contribution treasury (3060) and vassals (3710). The data sent to the window has no fields for them (`sim-api/src/view_world.rs:102-141`), and searches of `windows/` and `hud/` found nothing.

### Market
**P1-12 Search fails for accented names [LIVE].** Of 49 rows, "Linh Tuyền", "linh tuyen" and "Hoàng Thạch" each found **0**, though both goods were listed. "canh" found 2. The query is stripped of accents; the item text is not (`market/route.tsx:142-143,379`). Fix: `fold()` both sides.

**P1-13 The Shadow desk sells made-up stock [LIVE, CODE].**
- The tab always shows (`market/route.tsx:73`); v1 shows it only where a desk exists (`market_window.gd:399-407`).
- Its 3 lots are the ordinary showcase at ×1.35 with invented ids (`market/MarketShadowDeskTab.tsx:52-59`).
- Away from a black market, Buy returned `not_black_market`. **At** one, the id matches no lot, so the backend would burn the stones and hand over a generic "Shadow Lot" artifact instead of the item shown (`actions/world_misc.rs:172-240`) [CODE].
- The fence shows ×0.72 (`:38`); the backend's fallback is 0.55 (`world_misc.rs:162`).

**P1-14 "Realized Net Arbitrage: 26 ready" is not arbitrage [SHEET, CODE].** It counts goods priced 10% or more from base (`market/route.tsx:157-160`). v1 shows real routes and blocked ones ("20 ready route(s) · 22 blocked").

**P1-15 The Pavilion tab is a market switcher, not a shop [CODE].** `market/route.tsx:430-472`. v1 has the showcase, pawn desk, season pawn cap and vault notice (`market_window.gd:2076-2130`). Pawning still exists in the Inventory window, and showcase items appear under Buy; the cap and vault notice were not found.

### Wiki
**P1-16 Tabs cover only 500 of 15,779 entries [LIVE].** The tab counts add up to exactly 500:

| Terms | Traits | Realms | Elements | Ties | Artifacts | Formations | Guides |
|---|---|---|---|---|---|---|---|
| 50 | 151 | 5 | 244 | 14 | 7 | 29 | 0 |

The backend cuts unfiltered results to 500 (`sim-session/src/views/story.rs:449-452`) and the window never sends a category (`wiki/route.tsx:70-77`). Effects, Đạo Đồ nodes, items and sects come after the cut, so they can only be reached by search.

**P1-17 Entries land in the wrong tabs [LIVE].** Qi Refining is under Artifacts; the Bắc Thần Ước pact, "Junior Self" and "Master" are under Formations. Sorting is by substring, such as "seal", "tie" or "kim" (`wiki/wiki_helpers.ts:213-252`). Guides is empty, so it shows every entry under a "GUIDES 0" heading (`wiki/route.tsx:102-106`).

**P1-18 "Back to entries" does nothing after opening the wiki from a link [CODE].** Clearing the selection falls back to the linked entry (`wiki/route.tsx:108-119,231`). Tab clicks hit the same problem. Back worked for an entry opened from the grid [LIVE].

### Combat
**P1-19 Several fight figures are invented [CODE]** (`fight/fight_dashboard_data.ts`):
- crit is never below 15%, even with no crits (355); ward, block, evade, attack and defence are made-up formulas (352-357)
- a fake "<element> Qi" buff appears when a fighter has none (333-344)
- "Dry at N s" is always 45% of the fight's length (475)
- the foe's formation is always "Three Flowers Crown", 100% filled (538-543)
- the "damage type" in the verdict can be a hit result such as "crit" (436)

**P1-20 "Apply Prep Talismans" always sends the same two [CODE].** `hoa_cau` and `kim_cuong`, with no choice offered (`fight/FormationBoard.tsx:476-479`).

### Đạo Đồ
**P1-21 Build Seeds (Đạo Chủng) and Benchmark (24 Fights) are missing [CODE].** v1: `ui/dao_do/dao_do_screen.gd:1324,1204`. No match in the v2 UI.

## P2

**Layout at 1280×720 [SHEET]**
- Character: tabs wrap to two rows; vitals labels wrap; the root-purity note and the Toxicity and Heart demon notes are cut at the window edge.
- Wiki: tabs wrap to two rows (v1 fits one).
- Character, Sect and Wiki: v1's pinned footer links are missing or scrolled out of view. The sect roster shows about one row.
- Combat: the foe's portrait frame is cut by the right screen edge.
- Market: "Singing Luan Bell Canon (Minh Lo…" is truncated.

**Character**
- "Interact" is shown first on the player's own sheet, where it has no actions (`character_helpers.ts:22-23`). v1 hides it (`character_window.gd:2791`).
- The English sheet says "Luyện Khí", "Linh lực" and "Thần thức"; the HUD says "Qi Refining".
- Portraits are chosen by hash, including sex (`portrait_resolver.ts:114`). The player's face changed after joining a sect [LIVE].
- Unrecognised gear always gets a sword icon (`character_helpers.ts:132`).
- Lineage marks every relative alive and in the viewer's realm (`CharacterTabs.tsx:404-415`).

**Đạo Đồ**
- `reducedMotion` and `colorblind` are fixed to off (`DaoDoScreen.tsx:320-321`), and data requests are always English (`dao_data_client.ts:94,309,325,344,366`).
- Tooltip word and wiki handlers do nothing (`DaoDoScreen.tsx:556-558`). Stats show raw keys (`dao_data_client.ts:215`), and `tay_mach_dan` appears as text (`SideTreePanel.tsx:92`, `WayPanel.tsx:222`).
- Once a side tree is held, clicking a template does nothing (`SideTreePanel.tsx:55-63`).
- Reset is enabled when an open node is selected, but only clears the plan (`DaoDoToolbar.tsx:195-197`).
- v1's top HUD bar, tab icons and start-element icons are missing [SHEET].
- Side-tree and Way points commit at once; v1 stages and confirms them.

**Combat**
- A debug "Flash: 3/3s" badge is visible (`PlaybackBar.tsx:237`), and the Autopsy lists effect keys and the seed (`AutopsyPanel.tsx:223,266-276`).
- With no opponent chosen, the first living person is used (`sim-session/src/views/fight.rs:212`). In the sheet that is a sect head with 124,513 HP against 601.
- The formation board shows raw condition and guard codes, and every diagram uses the same ring layout (`FormationBoard.tsx:68-75,304,379,432`).
- Selecting a formation slot does not load its current art or condition (`FormationBoard.tsx:251`). The small formation preview shows at most 5 slots, with labels cut to 6 characters (`fight_dashboard_data.ts:522,526`).

**Sect:** the great-sect cards use generic arena and event banners in place of v1's mountain paintings (`sect_helpers.ts:32-117`) [SHEET]. Member counts show only on the selected card (`SectGreatList.tsx:166`); v1 shows them on all.

**Market**
- Missing from v1: carry weight ("3/30 wt"), market tier and open state, element/root match, and rarity.
- Showcase prices always read 0% (`market_helpers.ts:173`), and tier is guessed from price (`:184`).
- Sell has no quantity control and ignores the category and sort menus (`market/route.tsx:363-427`).
- The Auctions tab only links on to the Auction window or enters a sale; v1 consigns from the tab.
- "cong phap" is shown without accents (`market_helpers.ts:170`) [SHEET].
- Quantity carries over between items and is not capped by stock (`MarketDetailPane.tsx:38`).

**Wiki:** category tabs do nothing during a search (`wiki/route.tsx:103,175-179`). v1's Contents pane, entry facts and links are missing, and most icons are picked by hash (`wiki_helpers.ts:271-353`).

## Speculative (not proven)
- Rating shows −12,509 on the character sheet. It may be a legitimate value.
- Both M and F1 are highlighted in the hotkey rail on the wiki sheet. Cause not checked.
- Mastery lets any of 19 groups be picked for any cluster (`MasteryPopover.tsx:80-93`). Server checks not read.
- v1 features not seen in these windows. They may live elsewhere or under another name, so check before filing:
  - Character: trait tiers, ambition, biography chapters and memories, combat groups, sustain, talisman pouch, benchmark, crafts, destiny perks, possess
  - Sect: rank ladder and seat facilities, teaching and manuals, talisman hall, hero, wonders, diplomacy actions, sovereign steering, observer intervene
  - Market: disruption banners

## Cleared
- **Đạo Đồ medallions are fine.** The sheet was captured during loading. Live, the overlay cleared in 3.2 s and every node on screen was painted. It does not block clicks (`dao_do.css:455`). Retake `dao_do.png` after the overlay goes.
- **No missing images** among 255 literal asset paths in the six windows and shared components. Paths built at run time were not covered.
- **Moved, not lost:** auction consigning and the claim box (Auction window), pawning (Inventory), breakthrough (Tribulation), talisman guards (Talismans), observer watch (HUD).

## Evidence gaps
- The combat sheet does not show the verdict card, so parity there is unproven.
- `_capture_v2.mjs` opens windows but never presses a button in them, which is how P0-1 and P0-2 got through.
- Live screenshots and scripts are in `%TEMP%\c05_probe\`, because this file was the only writable path. Copy them to `production/qa/evidence/` if they should be kept.
- Not read: `WayGlimpseModal.tsx` 200-397, `use_dao_test_controls.ts`. No Rust or TypeScript test suites were run. Vietnamese and Chinese were not viewed.
