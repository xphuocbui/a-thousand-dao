# Independent engineering and UI review · 13 December 2026

**NEEDS FIXES** · 0 P0 · 4 P1 · 11 P2 · 3 P3

At 1280×720, the mixed rankings board loses two columns, a developed character loses part of Vitals, and onboarding tips obscure workbench information. The Succession memorial lacks authoritative identity data. Fix those four before visual sign-off. The frame system largely works. One tier has a measurable gap, and the 1080p gallery predates the final frames.

Reviewed by Codex Independent Reviewer (gpt-6.3-astra, high). Source at `67d696da5`, evidence at `b8afb5d89`, integration baseline `cc61dd296`. This is a review of the delivered experience, including inherited issues. I identify carried-over behavior where relevant. No engine launch, GdUnit run, profiler session or interactive input test. All reproductions below are suggested checks derived from retained captures or code. No new runtime results are claimed.

## Findings by severity

| ID | Finding | Evidence |
|---|---|---|
| P1-01 | Mixed rankings lose Change, Fights and part of the podium | Realm 07 |
| P1-02 | Character Overview clips high-tier Vitals | Realm 05 |
| P1-03 | Hint covers workbench information and cuts off its own second line | Wave 6, 23–24 and 27 |
| P1-04 | Memorial substitutes an emblem and guesses the deceased's realm | Succession query and screen |
| P2-01 | Tier 3 exposes parchment inside the bezel | Realm 04, y=388 |
| P2-02 | Codex Seen badge falls below the contrast target | Wave 5, 12 |
| P2-03 | Barter replaces unrelated goods with identical art | Wave 6, 27 and both query paths |
| P2-04 | Auction labels locked funds as spendable | Wave 6, 26 |
| P2-05 | History IDs, untranslated rank changes and LT reach players | Codex, Rankings, Wave 6, 23–24 |
| P2-06 | Character keeps banned sticker icons in prestige slots | Realm 01–05, Character views |
| P2-07 | Responsive grid overbooks its width | Shared grid, Province, Abode |
| P2-08 | Different screens can show different faces for one person | Query and portrait picker |
| P2-09 | Rankings search and roster thumbnails scale poorly | Synchronous construction and full-size cache |
| P2-10 | Rankings offers dead links and a no-op Jump to me | Ranking input handlers |
| P2-11 | Refining repeats the blocker, Talisman leaves wide cards mostly empty | Wave 6, 23–24 |
| P3-01 | Frame proportions change sharply and small frames lack mipmaps | Realm 05–07 and imports |
| P3-02 | HUD repeats work and can retain the missing-art tooltip | HUD refresh path |
| P3-03 | Reusing a tiered host for a generic frame preserves old state | Shared frame update path |

Paths are repository-relative. Window filenames without a directory are under `src/ui/windows/`. Screenshot keys refer to `production/qa/evidence/uiux-council-2026-12-13/`. Coordinates use a top-left origin, starting at zero.

## P1 · Visible or functional defects

### P1-01 · Mixed rankings exceed the compact viewport

**Observed.** Compare `realm-frames/06-rankings-realm-medallions.png` with `realm-frames/07-rankings-top-mixed.png`. On the latter, Power ends at the scroll edge, Change and Fights disappear, and the third podium card extends past the right edge. Rows repeat “Hóa Thần” in adjacent fields. “Nguyên Anh” wraps twice per row. The second row's wider stale power shifts its left-hand cells relative to the header. The bottom frame and footer are also outside this capture. The partial podium at the top is consistent with vertical scrolling. The image alone cannot establish why the window extends below the viewport or whether that height persists.

**Reproduction and cause.** Open Vấn Đỉnh Bảng with the 55-person mixed list, long names, and a stale eight-digit power. At `rankings_window.gd:712–754,805–859`, eight compact columns consume at least 584 px before Name, against about 710 usable px. The unwrapped power label can exceed its 82 px minimum. Each row distributes space separately. `src/gameplay/session/game_query.gd:3159–3162,3172–3179` already includes realm in the stage label. The extra 96 px Realm column and the podium concatenation at `rankings_window.gd:653–669` duplicate that information. Horizontal scrolling is hidden at `game_window.gd:92–96`.

**Minimal fix.** Use a single crest plus full stage in compact mode, including the podium. Allocate one shared power width across header and rows and replace the stale suffix with a localized status cue and accessible detail when needed. Bound the name slot, preserving its full accessible name. Retain all numeric columns. Recapture at scroll zero and after Jump to me with the real host, including the footer.

**Why the gate missed it.** `tools/qa/crawl_ui.gd:180–182,768–777,851–858` disables rankings for the live traversal and injects a populated numeric board. `tests/unit/ui/ui_rankings_window_test.gd:254–256,370–422` checks a wide budget and small four-digit mixed rows with frame metadata. Add a populated compact mixed fixture with stale values, long names and a low player rank. Check final bounds after layout. The crawler already checks hidden horizontal overflow at `tools/qa/crawl_ui.gd:397–404`.

### P1-02 · High-tier Overview loses information on the right

**Observed.** In `realm-frames/05-realm4-hoa-than-char.png`, Spiritual Power and Heart Demon run behind the scrollbar near x=768. The bottom row is also in the fade. Compare the clear right edge in `01-realm0-luyen-khi-char.png`. Vertical scrolling is expected for a developed character and cannot recover the missing right edge.

**Reproduce and cause.** Inspect Mạc Quy Khư with five roots, variant detail and full traits. `character_window.gd:998–1033` reserves 180 px on the left and pairs Roots and Vitals on the right. The Roots inset expands to about 350 px in 05. Its variant name and origin share an unwrapped row at `3369–3398`. Vitals stays two across with untrimmed text at `3559–3562,3586–3609`. The available width no longer accommodates both. This also bypasses the R-5/R-6 shared layout in Overview. Interact uses the banner at `1093–1107`.

**Minimal fix.** Keep the compact portrait and cultivation summary together. Move long variant descriptions below the pair, wrap the origin, and stack the two insets if their measured minimums exceed the right column. Check the rightmost text bounds and the first readable section at 720p with both empty and full traits. Preserve full values in the existing tips.

### P1-03 · Onboarding competes with the workbench footer

**Observed.** With a pending hint at 720p, `wave6/23-refining-window.png` covers the lower blocker and `wave6/24-talisman-screen.png` obscures success and commit details. The second hint line is cut through the glyphs in both, as well as in `wave6/27-barter-window.png` and realm 05–06.

**Cause.** The existing allowlist includes both workbenches at `src/ui/greybox/map_screen.gd:11977–11994`. The full-screen branch at `6296–6326` bottom-docks the hint 10 px above the viewport edge with no reservation for the sticky action bar. `src/ui/hud/onboarding_hint_banner.gd:29–33,311–333` caps compact message content at 34 px despite an estimated two-line requirement of at least 38 px. The captured hint is already truncated before reaching the panel edge.

**Minimal fix.** Defer hints on workbenches with occupied footers or reserve a dedicated row above the footer. Measure the rich text after assigning width, include icon ascent and padding, then reposition on size change. Defer a hint that cannot fit. Check the complete second line, blocker, odds and action with a hint pending and after dismissal.

### P1-04 · The live memorial cannot reliably identify the deceased

**Static integration defect.** Open Succession after a higher-realm death with an epitaph omitting the realm or mentioning a different person. `src/ui/greybox/map_window_router.gd:281` routes to `src/gameplay/session/game_query.gd:6797–6808`. That method enriches heirs only. `src/gameplay/session/session_succession.gd:245–279` supplies no top-level portrait, realm index, realm label or age. The dead character and exact realm are still available at settlement, lines 169–186.

At `succession_screen.gd:586–617,661–678,1916–1931`, the live path therefore selects the karma emblem and infers a peak realm from prose, including English phrase counts. Unknown prose becomes tier 0. `wave6/25-succession-screen.png` illustrates the emblem and “three great realms” case. It does not prove a specific wrong live death. Heirs have their own numeric data at `src/gameplay/meta/karmic_rules.gd:341–342`.

**Minimal fix.** Add the deceased's portrait descriptor, name, actual realm index/label and age to the read-only succession view from the settled character. Use those fields for the memorial, distinguish missing expected art with PlaceholderArt, and omit unknown realm metadata on legacy views. Check the same character with different EN/VI epitaphs and after reloading the pending decision.

## P2 · Craft, consistency and scaling

### P2-01 · Tier 3 leaves a gap under the portrait

**Measured.** In `realm-frames/04-realm3-nguyen-anh-sect.png`, y=388 contains exact parchment RGB (227,212,174) across x=61–76, 78–86, 110–119 and 121–136, between the dark portrait and lower metal. `illustrated.gd:31–36,431–438` ends tier 3 at 0.91. In the 320×426 source this is an exclusive bottom of 388, while the connected transparent opening continues through row 393. Sampling only the centerline misses the recessed areas beside the gem.

**Minimal fix.** Try tier 3 bounds (0.09, 0.105, 0.91, 0.93). Source rows 45 and 394–395 sit under the opaque metal across this width. Check the existing Sect subject and a tall fight portrait. Keep the other tiers unchanged. Add an alpha-boundary check for the entire connected opening.

### P2-02 · The Seen pill loses contrast

**Measured.** In `wave5/12-codex-window.png`, the Seen text area x=717–748, y=500–511 ranges from #88624A to #D5C1A6. Even the brightest glyph pixel gives only **3.08:1** against the fill. The Known sample x=703–748, y=346–357 gives **10.12:1**. The Seen title itself reaches about 4.99:1. These are rendered-pixel samples, not a full accessibility certification.

**Cause and fix.** `codex_window.gd:548–573,1481–1485` fades the entire card to 0.65, including the 12 px state pill built at `illustrated.gd:930–964`. Darkening the title does not protect the badge. Apply the wash to the background and artwork only. Keep the badge opaque and recheck both knowledge and achievement states against R-1's 4.5:1 floor.

### P2-03 · Every Tier-1 trade item gets the same generic emblem

**Observed and traced.** In `wave6/27-barter-window.png`, a manual, an axe and ore all show crossed blades. `src/gameplay/session/game_query.gd:2018–2026,2051–2058` strips both icon and kind. `src/ui/greybox/map_window_router.gd:144–155` forwards those rows. `barter_window.gd:1165,2476–2531` consequently always hits the generic badge. Tier 2 also substitutes specific unrelated examples by category, including a fixed sword for artifacts, despite the player item copy at `src/gameplay/session/query_market.gd:971–993`.

**Minimal fix.** Supply the actual icon and kind on both trade paths via `src/gameplay/session/query_common.gd:153–191`. Respect named-art precedence. Use stripes if the expected icon is absent. Verify different goods and a missing named item in both trays.

### P2-04 · Auction header mislabels escrow

**Observed.** `wave6/26-auction-house.png` pairs “Your Purse: 12,261” with “Spendable Purse & Escrow: 139”. The console correctly explains that 139 is locked. `auction_house.gd:627–654,1054–1064,1903–1912` formats only the locked amount with a combined heading.

**Minimal fix.** Use a localized “Locked escrow” label for 139 and leave the spendable amount unchanged. Check zero escrow, nonzero escrow and the settled lot. No bid arithmetic change is indicated.

### P2-05 · Localized templates still expose internal values

- Open a known History entry. `codex_window.gd:516–530,659–664` passes the identifier directly to `assets/l10n/ui/en.po:4061–4062`. For example, `assets/data/world_history.json:83214` supplies `N-hermits_sages-01`. Use a localized event title or an annal/year heading. News already shields this case at `news_window.gd:435–445`.
- Enter a new ranking with Vietnamese active. `rankings_window.gd:824–834,888–894,936–945` renders the literal English state “new” while localizing the accessible version. Translate the cell separately from its state key. The current helper contract is asserted at `tests/unit/ui/ui_rankings_window_test.gd:101–105`.
- The Forge and Talisman captures visibly show “135 LT”, “386 LT” and “Ink 15 LT”. See `assets/l10n/ui/en.po:12624–12625,12736,13540,13880`. Replace the raw suffix in player-facing templates with the common localized currency name or icon and accessible unit.

The History and ranking-state paths predate this change. A clean key scan cannot guarantee R-12. The new `sect_window.gd:298–317,1337,2051–2052` also hardcodes language branches via a local variable. Move these strings into the catalog. See the scan limits below.

### P2-06 · Banned art remains in Character headers and Vitals

**Observed.** The pixel heart in Vitals is visible even on the first character in realm 01. `character_window.gd:55–63,3277–3283,3532–3535,3582–3586` still requests the legacy HP, qi, divine sense, toxicity, heart demon and Dao mark symbols. The registry maps these to the banned family, for example `assets/data/ui_symbols.json:138–139,160–161,174–175`. This is an inherited exception to the claimed R-2 sweep.

**Minimal fix.** Select painted alternatives for these header and tile slots without changing semantic inline icons globally. Check all six cells and the Roots header. Talisman also sends its chip through `talisman_screen.gd:2806–2811` and `src/ui/theme/rosewood_theme.gd:899–906` at 18 px. Reduce any element micro-pip to 16 px and retain the text.

### P2-07 · Stat grid omits gaps and does not reliably refold

**Static arithmetic.** Four 115 px tiles at 460 px produce four columns at `illustrated.gd:1050–1064,1102`. They need 478 px including three 6 px gaps. R-6 calls for two columns below 480. The helper also accepts a 96 px floor. `abode_screen.gd:791` asks for 110 and `sect_window.gd:1179–1183` uses 115 even when wide. `province_window.gd:38,2651–2654,2695–2705` repeats the gap-free test using the grid's own width, which its children can already have inflated. The retained wide Province capture fits, so this is a boundary defect.

**Minimal fix.** Derive capacity from the enclosing content width using floor((width + gap) / (minimum + gap)), enforce the 480 px four-item breakpoint, and reevaluate on usable-width changes. Apply 115/140 floors by mode and retain the four-to-two fold. Exercise widths 460, 479, 480, and the Province threshold including actual gaps.

### P2-08 · Portrait identity changes between views

**Static integration defect.** Compare an ordinary 30-year-old with a 200-year lifespan on Rankings and Character. `src/gameplay/session/game_query.gd:3162–3164,3190–3200` chooses “youth” below 30% of lifespan and “elder” above 75%. `src/gameplay/session/query_common.gd:374–398,411–424` uses age 24 and 92% plus authored aging flags. Type selection reads that look at `src/ui/portraits/portrait_picker.gd:96–102`. The ranking copy also omits base stage and forced aging. Separately, `GameQuery.player` at `game_query.gd:113–138` drops the cast key and birth year that the character helper reads at lines 95–109. This matters when continuing as an authored heir.

**Minimal fix.** Reuse the canonical descriptor builder with the already indexed sect information. Preserve cast and age inputs on the player path. Compare resolved portrait keys for a young adult, an older adult, forced aging, and a cast heir across HUD, sheet and rankings. These are inherited data differences exposed by the new presentation.

### P2-09 · Portrait work grows with every matching row

**Static scaling risk.** Search a large ranking for a common letter, then clear it and expand a large gap. `rankings_window.gd:387–397,805–815,948–953,975–978` builds every matching row synchronously, bypassing the normal 50-row limit in `assets/data/ui_windows.json:76`. Each now includes several extra controls. The 1080p Rankings capture shows a board of 5,001. No specific stall duration was measured.

Separately, `sect_window.gd:1476–1494,1524–1532` builds 44/48 px medallions. `illustrated.gd:519–533` reads back and caches full-width square copies indefinitely. A 1024² RGBA8 copy with mipmaps would cost about 5.3 MiB per distinct image, in addition to the source retained by `src/ui/portraits/portrait_picker.gd:107–121`. Actual format and residency were not profiled. This is retained texture memory, not evidence of orphaned nodes.

**Minimal fix.** Page search hits and large gaps, keeping the total count and keyboard navigation. Resize derived square textures to the largest required display scale before uploading, or use a UV crop in the medallion shader. Bound the cache and profile repeated roster/search cycles. Keep separate fade and ring parameters per instance.

### P2-10 · Inert ranking controls invite input

**Static reproduction.** Search for a name excluding the player, then activate Jump to me. `rankings_window.gd:112,366,387–393,918–933,964–967` enables Jump from the unfiltered rank while the filtered tree contains no player row. The handler silently returns. The player's own underlined name in both podium and table is a LinkButton with no pressed handler at lines 635–644 and 816–822. The row also takes focus at 872. See the underlined self entry in `wave5-1080p/15-rankings-window.png`.

**Minimal fix.** Clear the filter and jump after layout, or disable Jump with a reason when filtered out. Route self links to Character or render ordinary text. Keep one actionable keyboard/gamepad target per name and check Ctrl+F, Tab, accept and return focus. The decorative frame overlay itself ignores pointer input.

### P2-11 · Workbench cards spend space without improving the decision

**Observed.** `wave6/23-refining-window.png` prints the same “Needs 120 more structural value” on the disabled button and below it. The inherited branch at `refining_window.gd:3335–3349` already exposes the reason to assistive technology and the tooltip. `wave6/24-talisman-screen.png` stretches each template over roughly 1,190 px, with most information in the left 300–550 px. `talisman_screen.gd:1415–1466` stacks the metadata beneath the name even when room is available. That misses the R-4 dead-space and R-7 density goals.

**Minimal fix.** Keep one wrapped reason and a short locked CTA. On wide template rows move tier, level and owned count into aligned fields, using the remaining width for lock status. Preserve stacking on narrow rows. Check for at least four readable choices or one complete decision and its preview with the footer visible.

## P3 · Minor issues

### P3-01 · Frame aspect and minification

`illustrated.gd:393–398` scales the complete 320×426 ornament to its host. Relative horizontal stretch is about **1.89×** at 136×96 Overview, **1.25×** at 90×96 HUD and **1.05×** at 30×38 Rankings. Compare the flattened crown in realm 05 with the row crowns in 06–07. The row detail looks granular. All five `assets/ui/ornaments/frame_portrait_realm_{0..4}.png.import` files disable mipmap generation at line 26 despite the mipmapped filter. Test mipmaps or a dedicated small rendering, and preserve crown geometry in a landscape variant if keeping Overview wide. Recheck the aperture after any reslicing. The face uses aspect-preserving cover, so these ratios describe the metal only.

### P3-02 · HUD refresh repeats setup and can leave a stale tooltip

`src/ui/greybox/map_screen.gd:2322–2343,2493–2498,2735,3195–3240` updates the frame from the snapshot, then again via bubbles. This recreates three style boxes twice and invokes the aperture helper three times on a normal refresh. With missing art followed by valid art, line 3217 sets the placeholder tip but the success path never restores the normal tip assigned at 1449 and 6837. Build styles once, update the frame only on tier changes, and set both tooltip states when switching art. Keep realm updates independent of texture identity.

### P3-03 · Generic frame fallback retains the old aperture

Call `attach_realm_portrait_frame(host, 4)` then call it with −1 on the same panel. `src/ui/theme/ui_symbols.gd:344–350` returns the generic frame, while `illustrated.gd:400–408,431–438,467–474` skips the clip update and leaves tier-4 metadata, hidden corners and the empty panel behind. A missing positive tier texture also uses that tier's aperture for the generic asset. Current consumers usually create new hosts or normalize to 0, so no live failure is inferred. Resolve frame and aperture as a pair, clear stale metadata on generic fallback, and check 4 → generic → 1 with unchanged child counts.

## What holds up

- **Frame layering.** The same named overlay, host, clip and background are reused on positive-tier updates. The child collection is copied before reparenting. The host keeps an explicit minimum while the moved art relinquishes its own. I found no repeated-call node leak or minimum-size collapse in the inspected callers. `illustrated.gd:182–197,333–350,383–474` preserves top cropping and uses covered fit. A changed aperture can crop a little more, but I found no stretched face. `tests/unit/ui/ui_wave1_primitives_and_way_icons_test.gd:252–312` covers the positive-tier structure and update.
- **HUD and combat.** Z3 spans y=588–714 at 720p and 948–1074 at 1080p from `src/ui/greybox/map_screen.gd:1435–1447`. The toolbar starts no earlier than x=130 at line 6268. Realm 05–06 show the nameplate and crest clear of the toolbar. The clip, art and crest ignore input, with the crest last. Snapshot and player reads carry numeric realm independently of a cached face. Loading calls the session swap and refresh at lines 7958–7973. Breakthrough and load behavior were traced statically. Fight builds fresh portraits on phase changes at `src/ui/fight/fight_screen.gd:9527–9565,9651–9653`, and the detail card checks numeric and portrait metadata at `src/ui/fight/fighter_card_view.gd:786–802`.
- **Information hierarchy.** Realm 04 puts holdings and lore below the Sect head. The nameplate and facts end about 17 px apart, within R-5. Character Interact uses a 136×152 compact and 164×184 wide banner. Relationships retains a separate feud tint and deceased treatment at `relationships_window.gd:645–664`. The wide Province and Abode captures show legible four-tile strips and Abode's single away notice.
- **Shared components.** `window_ui_helpers.gd:242–258,289–343` centralizes surface and active-tab styling. `illustrated.gd:1002–1042,1194–1244` keeps section ornaments and Way badges out of the pointer path. `src/ui/dao_do/dao_way_icons.gd:547–579,742–766,773–829` caches by path or atlas key and gives an ordered fallback. The round shader is shared while material state stays independent. The Sect head, Rankings rows and Relationships use appropriate numeric data where supplied.
- **World integration.** News renders through the current locale and keeps raw IDs in hidden metadata at `news_window.gd:435–445,524–536,576–581`. Wiki details and index both consult enabled glossary data at `wiki_data.gd:372–389,605–624`. The source contains 84 enabled records. Sect consumes wonder identity/lore and teaching manuals at `sect_window.gd:1262–1280,2409–2484`. No direct UI session database access was found.

## Evidence and rule coverage

**Inputs found.** Pinned Godot 4.7.1 reference, project configuration, UI rules, Council ruleset, ADR-0006 and ADR-0010, requested source and registries, crawler and targeted tests, all 17 requested screenshots and all five source PNGs. I additionally inspected four compact Wave 5 screens. **Absent from the requested evidence** are final-tier 1080p captures, a post-frame Interact capture and dynamic traces for keyboard/gamepad, reload, memory and motion. The project's accessibility target is Standard (`design/accessibility-requirements.md:48–50`). Full runtime accessibility and performance remain unassessed.

| Captures inspected | What they establish |
|---|---|
| `realm-frames/01-realm0-luyen-khi-char.png`, `02-realm1-truc-co-char.png`, `03-realm2-ket-dan-char.png` | Readable face crops and progressive metal, jade and gold treatments. The earlier HUD geometry differs from 05–07. |
| `04-realm3-nguyen-anh-sect.png`, `05-realm4-hoa-than-char.png` | Tier-3 seam, tier-4 crop and Vitals limit. |
| `06-rankings-realm-medallions.png`, `07-rankings-top-mixed.png` | Numeric and mixed board comparison, small frames and compact overflow. |
| `wave6/23–27` | Refining, Talisman, Succession, Auction and Barter at 1280×720. |
| `wave5-1080p/02,09,15,16,22` | Sect, Province, Rankings, Abode and Fight at 1920×1080. Rankings still has round portraits and Fight has matching generic frames. These establish earlier layout only. |
| `wave5/12,19,20,21` | Compact Codex, Relationships, News and Wiki. Wiki repeats the complete truncated window title in its readable hero. |

**Asset measurements.** Each source is 320×426 RGBA. The central 50% in both dimensions has maximum alpha 0. Outer-edge maximum alpha per tier is 5, 3, 4, 2, 2 out of 255. I found no conspicuous straight splice from thinning. I flood-filled pixels below alpha 128 from the center and separately from the outer corner, comparing against rounded normalized clip rectangles. Uncovered opening pixels for tiers 0–4 were **0, 0, 0, 918, 0**. No exterior-connected transparent pixels fell inside the five rectangles at that threshold. Tier 3 has 911 uncovered pixels at the bottom and seven at the top. This measures source coverage, with the Sect screenshot confirming the visible lower seam.

**Static scan.** Scanned 98 UI GDScript files, including 41 changed scripts. No literal U+2605, direct `session.db` or `session.gd` access, or matches to the two locale-branch patterns in `tools/l10n/lint_strings.py:41–47` on non-comment lines. There is **one** direct built-in tooltip assignment, the existing centralized clear at `src/ui/tooltip/tooltip_layer.gd:121–128`. Zero added assignments and zero nonempty ones. Keep that clear. Regex results do not cover the Sect language alias or the existing `active_locale() == "vi"` at `wiki_data.gd:214–222`. All 215 symbol entries and all 15 ornament entries point to present files. `assets/data/ui_windows.json:9` widens Inventory from 0.50 to 0.60 and retains 0.62 for Character and Rankings.

| Rules | Assessment |
|---|---|
| R-1, R-2 | Gaps in Seen contrast and prestige art, P2-02 and P2-06. |
| R-3, R-11 | Shared active tabs and restrained Settings are supported by the inspected code at `window_ui_helpers.gd:289–343` and `game_menu.gd:2017–2099`. No duplicate primary action identified in the sampled captures. |
| R-4, R-5 | Sect and Interact use the shared banner. Overview, Barter and Talisman have the exceptions above. |
| R-6, R-7 | Compact rankings, Vitals, grid thresholds and workbench density need work. Ranking search explicitly keeps 148 px at `rankings_window.gd:353–361`. |
| R-8 | Shared Way art path found in Dao, Glimpse and Event cards. No independent runtime uniqueness test. |
| R-9 | Obstacle candidates exist at `src/ui/tooltip/tooltip_layer.gd:1300–1359`. The separate hint layout overlaps actions. No per-frame allocation or live tooltip certification. |
| R-10, R-12 | Duplicate blocker and visible internal values remain. |

**Recommended acceptance check.** Retain fresh 720p and 1080p images of the same high-tier character, populated mixed board, Sect head, both workbenches with hints, and a real post-death memorial. Verify one same-face tier transition and reload, a missing-to-valid portrait, and keyboard navigation through filtered rankings. The archived crawler result covers a narrower set of states.
