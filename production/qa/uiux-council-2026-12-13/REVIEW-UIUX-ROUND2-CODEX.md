# Tri-Review verification · Round 2 · 13 December 2026

**NEEDS FIXES · 7.6/10**  
Codex Independent Reviewer · gpt-6.3-astra · high

**13 CLOSED · 5 PARTIAL · 0 OPEN** across the 18 Round 1 findings. The release blocker is **P1-05**. The new suppression rule removes first-use guidance in Abode and conflicts with a standing UI test. The next most consequential errors are an inverted talent indicator and a selected Talisman control that clears material choices.

The compact board now fits. The podium feels earned, the small round portraits make ranks easier to scan, and the aged face in Character reads clearly under the amethyst crown. The most disruptive moment is Succession. Two music notices cover the first heir while the memorial names two different people. The conflicting names are a problem with the evidence. I found no corresponding live identity mix-up in the new settlement code.

## What I verified

Found and reviewed the uncommitted 37-file diff against `HEAD b8afb5d89`, the Round 1 Codex report, implementation and test paths, EN/VI catalogs, the pinned Godot reference, and all ten requested 1280×720 captures. I directly inspected the revised tier-4 PNG and sampled source alpha and screenshot pixels. `git diff --check HEAD` returned 0. No Godot, GdUnit4, interactive navigation, live save/reload or profiling run. No fresh 1080p, active two-line hint, Tier-1 Barter or settled-death capture was supplied. I distinguish source conclusions from observed pixels below.

Paths are repository-relative. Bare window filenames refer to `src/ui/windows/`. Capture numbers refer to `production/qa/evidence/uiux-council-2026-12-13/trirev-after/`. Original IDs remain stable. PARTIAL means a specific residual issue or conflicting evidence, identified in the last column. Priorities in the findings section describe the remaining impact.

## Round 1 closure

| ID | Status | Verification |
|---|---|---|
| P1-01 | CLOSED | 06 and 07 show three complete cards, seven compact columns including Change and Fights, the footer and the bottom frame. The stale 11.9M row stays aligned. `rankings_window.gd:770–814,848–890,967–1036` removes the duplicate compact realm, bounds cells and keeps full power in the tip. See P3-04 for residual text trimming. |
| P1-02 | CLOSED | 05 keeps Spiritual Power and Heart demon inside the right edge. Variant metadata now wraps, and compact Vitals allow shrinking at `character_window.gd:3378–3403,3546–3624`. The last row falls below the vertical fold, with visible scrolling and a pinned footer. The original unreachable right edge is fixed. |
| P1-03 | CLOSED | The onboarding banner no longer occupies the workbench footer. `onboarding_hint_banner.gd:289–354` measures height and permits two lines with padding. No visible two-line banner in this set to certify glyph clearance. The overbroad suppression and separate music layer are P1-05 and P2-12. |
| P1-04 | PARTIAL | The live data defect is addressed. `session_succession.gd:216–238,262–340,439–441` captures the dead character, reconstructs from the matching player/record if metadata is absent, and clears on succession. `game_query.gd:6818–6839` builds the portrait. `succession_screen.gd:612–643,680–722,1987–2003` honors unknown realm and no longer infers it from prose. Capture 25 contradicts itself. See evidence note below. |
| P2-01 | CLOSED | 04 has continuous portrait coverage at the lower bezel. The revised tier-3 opening fits the clip across its full width, including the recesses beside the gem. |
| P2-02 | CLOSED | 12 shows an opaque Seen pill. The sampled contrast is 10.65:1. `codex_window.gd:548–578,1518–1531,2076–2083` separates panel/art fade from child text for knowledge and achievements and restores matched rows after search. |
| P2-03 | PARTIAL | 27 shows distinct Tier-2 goods. `game_query.gd:619–636,2009–2085` supplies both paths with kind and icon. A missing named image still loses its identity in Tier 1. |
| P2-04 | CLOSED | 26 distinguishes Your Purse 12,261 from Locked Escrow 139. `auction_house.gd:654,1914–1924` formats the locked amount with a dedicated catalog key. No bidding arithmetic change. |
| P2-05 | PARTIAL | History uses a localized heading/year at `codex_window.gd:518–528,668–702`. Ranking movement maps to EN/VI new/mới, Sect uses catalog entries, and 23–24 show stones. Newly prominent Talisman descriptions still use simulation text. |
| P2-06 | CLOSED | 05 replaces the pixel heart and legacy header art. `character_window.gd:55–64,3265–3267,3548,3600–3604` supplies painted Vitals and Roots symbols. `talisman_screen.gd:3009–3017` sizes the element icon at 16 px and retains the label. |
| P2-07 | CLOSED | `illustrated.gd:1096–1111` counts gaps. Four 115 px tiles with 6 px gaps fold at 460 and 479 and fit at 480. Four 140 px tiles need 578. Sect, Province and Abode now use mode-specific floors and enclosing-width callbacks at `sect_window.gd:1140–1195`, `province_window.gd:2695–2723`, `abode_screen.gd:394–410,814–857`. Static arithmetic plus 04, no live resize claim. |
| P2-08 | CLOSED | `game_query.gd:95–111,127–128,2298,3184–3212` uses the shared character path and canonical `portrait_fields` with indexed sect data, cast, birth year and age-band inputs. The former lifespan-only shortcut is gone. |
| P2-09 | PARTIAL | Initial search and gap expansion are limited to 60. Derived tall-portrait crops are reduced to at most 192² before mipmaps and bounded to 128 FIFO entries. Repeated Show more still rebuilds all previously loaded rows. |
| P2-10 | PARTIAL | Jump clears an excluding filter, rebuilds and focuses the player. Self-links now emit `person` and reach the sheet through `map_screen.gd:5699–5700,4385–4394`. The table still has two focus stops per person and expansion destroys the focused control. |
| P2-11 | CLOSED | 23 has one wrapped structural blocker and a short locked action at `refining_window.gd:3402–3435`. 24 separates identity/effect, tier, requirement, owned count and action, with a stacked fallback at `talisman_screen.gd:1484–1490,1564–1643`. The new action has a separate behavior defect, P2-14. |
| P3-01 | CLOSED | All six frame imports enable mipmaps. 05's 92×118 and HUD 76×94 sockets are close to the source ratio. 06–07 reserve detailed crowns for podiums and use simple realm rings on small rows. |
| P3-02 | CLOSED | `map_screen.gd:3201–3258` caches three styles, skips unchanged realm overlays, restores normal tips after placeholders and updates the art independently. Session swaps reset cached state. |
| P3-03 | CLOSED | `illustrated.gd:399–417,480–507` pairs the generic texture with its fallback aperture, clears tier metadata and resets fade on reuse. The generic source opening fits. The structural test now exercises 4 → −1 and fade reset. |

## Remaining and new findings

| Priority | Active IDs |
|---|---|
| P0 | None |
| P1 | P1-05 |
| P2 | P2-03, P2-05, P2-09, P2-10, P2-12, P2-13, P2-14 |
| P3 | P3-04 |

P1-04 remains partial for evidence only and is excluded from active defect counts.

### P0

None found.

### P1-05 · New · First-use Abode guidance is unreachable

`src/ui/greybox/map_screen.gd:11977–11998,12011–12015,12050–12063` suppresses every visible full screen and returns before asking the advisor for hints. Opening Abode is the condition for `hint_first_abode`. Closing it removes that condition. The Field/Alchemy context also exists only while that section is open. See `src/gameplay/session/advisor_focus.gd:705–709,724–725`. This loses instruction precisely when a new player needs it.

The unchanged `tests/unit/ui/polish_s3a_frontdoor_settings_test.gd:309–317` explicitly expects Abode, Đạo Đồ, Refining and Talismans to allow hints. All four assertions conflict with the new branch when the screens are visible. This is a verified source conflict, not a reported test run.

**Acceptance** — Allow contextual teaching in a reserved area, or retain the eligible tutorial until a safe placement exists. Keep occupied commit bars clear. On a fresh profile verify Abode and Field/Alchemy guidance, dismissal, and a two-line hint. Preserve the existing workshop contract or explicitly reconcile the intended deferral behavior with the test.

### P2-13 · New · A talent penalty can display as a boost

At `character_window.gd:3433–3447`, any grade difference or parenthesized grade description sets `boosted` before the negative bonus branch. `src/gameplay/session/game_query.gd:2383–2399,6142–6149` supplies effective grade in `grade`, innate grade in `base_grade`, and signed bonus separately. A base Ngộ tính of 63 with Slow −6 yields 57, falling from Thượng to Trung. The compact tile says **Trung ↑**. These are valid inputs from `assets/data/traits.json:2391–2421` and `assets/data/character_attributes.json:12–18`. Use the signed change first. Check negative, zero and positive changes across a grade boundary.

### P2-14 · New · The selected Talisman action clears manual choices

In 24 the player is already on Draw. The new right-hand “selected” button remains enabled. It and “Open in Draw Tab →” call `select_template(tid)` at `talisman_screen.gd:1614–1624`. That method clears manual quantities and catalyst even on the current template, then recreates the compact scroll area at lines 522–534 and 870–915. The action does not move to the preview. Choose materials, then press the current row's status to reproduce the loss of the draft. No inventory loss is implied. Make active status inert, guard same-ID selection, and have a genuine preview action reveal the preview without resetting its inputs.

### P2-12 · Existing layer · Music notices cover decisions on five screens

The single notice occupies approximately x=388–728, y=592–657. A second begins around y=522. In **23** it masks part of Ignite Furnace. In **24** it covers the preparation effect. In **25** two notices cover heir details and the choice area. In **26** they hide current-bid and escrow details. In **27** the upper one crosses the manual's ask. The same stack sits clear of the shorter windows in 04–07 and 12.

`src/ui/greybox/map_screen.gd:6364–6372,7881–7886,7904–7912` positions the stack relative to the toolbar and posts each track start. These screens are outside the deferral list. Notices time out after three seconds by default. This is temporary visual obstruction, with no established input block. `src/ui/hud/toast_stack.gd:97–102,127–135` queues future notices only. Coalesce track changes into the music widget or relocate both existing and incoming music notices when a decision opens. Retain gameplay alerts. Check a track change immediately before and during the screen transition.

### P2-03 · Residual · Missing Tier-1 art can still become a false sword

`src/gameplay/session/query_common.gd:159–164` intentionally returns an empty icon when a named artifact lacks its painting. Tier-1 sell and buy rows retain kind and icon but drop `named` and the underlying item at `game_query.gd:2031–2040,2065–2076`. The router forwards those rows unchanged at `src/ui/greybox/map_window_router.gd:144–155`. With only `kind=artifact` and an empty icon, `barter_window.gd:2512–2538,2607–2608` falls through to the existing Phi Kiếm art. Tier 2 preserves the inner item. Pass a named key or explicit expected-art-missing flag through Tier 1 and verify striped placeholders on both sides. 27 shows Tier 2 only.

### P2-05 · Residual · Raw Talisman effect text has moved into the list

24 says “0-spiritual-power” for both the fire hit and shield. It can read as zero effectiveness. The screenshot's fixture at `talisman_screen.gd:3317,3338` is cleaner than the live input. The new row reads `td.desc` directly at 1579–1585. `src/gameplay/session/query_talismans.gd:466,495–501,558` copies it from `assets/data/crafting_talismans.json:176,210,383`, which includes `U_r[tier]`, `W4_tal` and `ward_more`. The locale sidecars already have player-facing descriptions. Resolve the same localized description for row, tooltip, search and preview. Express a zero cost separately from the effect, for example “Deals Fire damage based on tier. Costs no spiritual power.” Verify EN and VI using the live query.

### P2-09 and P2-10 · Residual · Paging rebuilds the list and loses keyboard position

`rankings_window.gd:109–113,491–510,1136–1193` increments a cumulative limit then calls `show_view`. `game_window.gd:189–210` detaches and queues the old body and resets scroll. The caller restores a scroll number alone. After three search batches it constructs 180 rows again, with no bound on accumulated live rows. The square cache cannot free textures still referenced by displayed controls. This is a structural scaling issue, with no measured stall duration.

The Show more button disappears with the old tree. Neither expansion path restores focus. Separately, the row handles Accept at `rankings_window.gd:1048–1054` and its normal focusable name button at 959–963 opens the same person. The podium already uses a single focus stop at 755–766. Append only the new batch or page a bounded window, focus the first newly revealed row after layout, and leave one keyboard target per row. Verify Ctrl+F, two expansions, Tab, Accept and filtered Jump to me.

### P3-04 · Compact labels lose useful endings

In **05** the numbers survive, but the grade after each visible purity is cut to fragments such as “94 Cực…” and “77.5 Th…”. `character_window.gd:3323–3350` gives the combined label 58 px while the bar stretches to about 140 px. The full value remains in the tip and accessible name. Give the text some of the bar width. In **07** rank 5 ends at “Nguyên Anh Đại viên …”. The 200 px Stage cell loses 20 px to its crest. The full stage is in the accessible name, absent from the ordinary row tip at `rankings_window.gd:1079–1105`. Reallocate a little Name width or expose the full stage there.

In **04** “Đoàn Ngọc Hà…” on the 90 px plate is less costly because “Đoàn Ngọc Hành” is legible immediately alongside. A two-line plate would help if it fits without pushing the facts down. I would keep the present portrait proportions.

### P1-04 · Evidence gap only · The memorial capture tells two stories

**25** labels the face “Võ Danh” while the epitaph opens “Here rests Lâm Phong”. `src/ui/greybox/map_screen.gd:10560–10581` contains that fixed epitaph. The checked-in fixture alone does not explain every field shown. Treat this as conflicting evidence. The new live route takes name, realm, age and portrait inputs from the same death, so I would not change the live data model on this image alone. Close verification with the same settled character before and after reload, changing the epitaph language and omitting any realm mention. The face, name and crest should stay consistent.

## Engineering and visual checks

- **Window and HUD geometry.** `window_host.gd:70–87,625–632` removes the child's vertical minimum from the holder's reported minimum, sorts into its allocated rectangle and restores automatic body scrolling. It exempts exterior chrome such as Province's wing. The supplied Z6 frames end at about y=586, clear of the 76×94 Z3 portrait. Clipping alone cannot establish reachability for every other window. The new rankings test at `tests/unit/ui/ui_rankings_window_test.gd:444–568` checks structure, formatting and routing on a standalone compact window, without measuring post-layout rectangles inside the real host.
- **Portrait rendering.** Direct inspection of `assets/ui/ornaments/frame_portrait_realm_4.png` shows gold scrollwork, indigo-violet enamel and a high central crown. The opening leaves the face clear in 05. Flood-filling alpha below 128 from the center and outer corner and comparing rounded clip bounds gave zero uncovered opening pixels and zero outside-connected pixels inside each tested clip. Tier 3 used (29, 45) to (291, 396), tier 4 (26, 64) to (294, 392), and generic (13, 14) to (243, 326), with right and bottom exclusive. The full crown is most effective on the podium and sheet. Row rings keep the table quieter.
- **Shared primitives.** `ui_symbols.gd:56–69,391–442` maps painted window art and centralizes realm selection with an unknown sentinel. Fight adds a separate side accent, the fighter detail uses a 56×72 socket, and Relationships combines deceased and feud tints. `illustrated.gd:496–506,542–578` restores both clip and frame tint and keys shared materials by normalized tier plus fade, at most 12 combinations. The FIFO limits derived cache entries, not all portrait memory. No fresh combat or Relationships captures were available.
- **Contrast.** In 12, x=717–746 and y=511–523 on Seen give modal fill #5C2A1A and brightest text #FFF4D8, approximately 10.65:1 versus Round 1's 3.08:1. Known gives 10.12:1. These are rendered-pixel samples, not a full accessibility audit.

## Player feeling and sign-off

The mountain panorama and close-set Sect facts make the institution feel inhabited. The brass trim and aged portrait in 05 give a long life more weight than the raw rating does. The strongest change is the separation between ceremonial portraits above the board and fast comparisons below. The weakest moment is being asked to choose a successor while two song titles interrupt the epitaph and obscure the heir. A quiet memorial, trustworthy grade arrows and controls that preserve a player's choices would do more for this pass than additional ornament.

Resolve P1-05 first. Then verify the signed talent change, repeated selection, missing named art, live localized descriptions and keyboard pagination. Retain a coherent death/reload pair and the five decision screens during a track transition before visual sign-off.
