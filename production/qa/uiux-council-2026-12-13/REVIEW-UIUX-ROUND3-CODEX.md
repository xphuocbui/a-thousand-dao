# Round 3 independent UI/UX verification · 13 December 2026

**NEEDS FIXES · 8.5/10 · 0 P0 · 0 P1 · 6 P2 · 3 P3**

Round 1 **NEEDS FIXES** (four P1s, no numerical score published) → Round 2 **7.6/10** → Round 3 **8.5/10**. The original onboarding blocker is closed. **Hold the UI commit** for the P2s below. The board now reads well at both captured resolutions, yet the desktop layout can squeeze out the entire Name column at 125% scale. A second click on a selected crafting tier can still discard a draft.

## Evidence and limits

Found the three Round 2 reports, the Round 1 Codex review, the pinned Godot 4.7.1 reference, UI rules, Standard accessibility target, source, catalogs, tests and **16/16** requested Vulkan PNGs. I inspected the working tree against `HEAD b8afb5d89` (47 tracked files), plus **untracked** `tests/unit/ui/ui_talisman_screen_test.gd` and `tools/qa/check_player_prose_tokens.py`. Include both when staging. `git diff --check HEAD` returned 0. I checked the 12 base Talisman IDs against all three sidecars and found matching sets and populated descriptions. I did not launch Godot, run GdUnit4, replay input, profile frames or test save/reload.

**Reported by the commissioning team, not rerun here** — 91/91 UI suites (806 cases) plus `codex_ui_test.gd` passed, with Rankings 19/19 on rerun. The UI crawl reported 657/657 screens, 0 text, 0 layout, 0 runtime and 0 orphan delta. Localization CI with `--skip-godot` passed with 4,227 UI keys, 100% VI/EN parity and 0 violations. The player prose check reported 0 violations in 108 fields.

Window filenames below are under `src/ui/windows/`, query files under `src/gameplay/session/`, and `map_screen.gd` under `src/ui/greybox/`. Numbers refer to captures in [trirev-r2](../evidence/uiux-council-2026-12-13/trirev-r2/). Findings distinguish source inspection, calculated exposure and observed pixels.

## Remaining findings

**P0 — None found. P1 — None found.** No evidence of an irreversible command firing without confirmation or loss of owned items.

### P2

1. **The mixed board can lose names at 125% UI scale.** Calculated from 32 and code. At 1920×1080 with 125% scale, the layout is 1536×864 (`src/ui/hud/ui_scale.gd:21–42`). Desktop starts at 1500 and Rankings gets 62% of viewport width less its 16 px left inset (`assets/data/ui_windows.json:7–9`, `map_screen.gd:5615–5641`). The nine-column row spends 804 px on fixed cells and 64 on gaps **before Name**, whose minimum is zero (`rankings_window.gd:144–155,864–886,890–934,978–1004`). In 32, Name starts near x=154 and Sect at x=396, leaving about 234 px after the gap. The panel loses 238 px at 1536, or 260 at 1500. Even 1600 leaves roughly 36 px with the same chrome. The body hides horizontal scrolling (`game_window.gd:92–96`). Choose columns from available row width with a guaranteed Name budget, dropping the redundant Realm first. Check a populated, scrolling mixed board at 1499, 1500, 1536, 1600 and 1920, including 1080p at 125%. Assert usable name width and a visible last cell. The crawl targets only 1280 and 1920 (`tools/qa/crawl_ui.gd:17–18`).

2. **The new hint position can cover Refining tabs.** Projected overlap, not a simultaneous capture. In 33 the compact two-line hint spans approximately x=360–920, y=122–176. In 23 the Natal Bond tab occupies x≈365–483, y≈157–185. Both use the same host top bar. `map_screen.gd:6296–6344,12093–12110` places the hint over the existing contents. `refining_window.gd:1290–1323` reserves no space for it. The message consumes mouse input (`src/ui/hud/onboarding_hint_banner.gd:118–124`). An unspent Dao point can trigger guidance in Refining (`advisor_focus.gd:710–711`). The banner is dismissible, but it can hide the label and intercept clicks. Reserve a strip or use a screen-specific free rectangle. Keep Abode teaching enabled. Test a genuine two-line hint with a gameplay toast over Refining and check the actual tabs and footer. The new probe injects on Talismans only and compares bottoms against viewport height minus 85 (`tools/qa/crawl_ui.gd:499–532,1114–1135`).

3. **Rankings can move keyboard focus out of sight.** Source verified. Row focus only redraws the ring. Both append paths defer `grab_focus`, while only Jump calls `ensure_control_visible` (`rankings_window.gd:105–107,1071–1086,1222–1230,1272–1274,1308–1310`). The inherited scroll container does not enable [Godot focus following](https://docs.godotengine.org/en/stable/classes/class_scrollcontainer.html#class-scrollcontainer-property-follow-focus). In 07 only five rows fit. Tab beyond them or toward Show more on a 120+ match search. Focus can advance while the viewport stays behind. The test checks node identity and `has_focus()` for 60→75, without checking visibility (`tests/unit/ui/ui_rankings_window_test.gd:579–614`). Follow focus for rows and gap buttons, and reveal newly inserted targets after layout. Check two search batches, two gap expansions, reverse Tab, Accept and filtered Jump. Assert that the focus rectangle fits the scroll viewport.

4. **Talisman re-selection still has two inconsistent paths.** The active template action is safely disabled. Its name is a [toggle](https://docs.godotengine.org/en/stable/classes/class_basebutton.html#class-basebutton-property-toggle-mode), however, and the same-ID early return leaves it unpressed after a click while the row still says Selected (`talisman_screen.gd:537–539,1561–1575,1643–1650`). More importantly, set manual quantities and a catalyst on a scaled template, then press the already-active tier. Every tier button calls `select_tier`, which clears both fields even when the effective tier is unchanged (`:600–609,1802–1813`). Guard unchanged tiers and keep radio-style selection latched. Exercise real button activation with the picker open and compare `current_draw_params()` before and after. The new test seeds the fields directly, leaves the picker closed and calls the template method. Include the compact preview's final visible rectangle after the rebuild at `:556–596`.

5. **Confirm Seal permits background shortcuts.** Inherited, verified in source. The modal contract requires Tab and F6 containment (`design/ux/talisman-screen.md:69`). At `talisman_screen.gd:780–841,3187–3213`, F6 walks background controls, Ctrl+Tab and shoulders can change tabs, and gamepad Y toggles the underlying picker. Only plain Tab reaches the modal trap. From default Cancel, F6 starts at index −1 and advances to the first workshop stop. Closing the picker clears choices (`:613–621`), and Confirm reads the current parameters (`:2941–2947`). Handle modal input first, contain navigation, and test that shortcuts leave the tab, parameters and confirmation unchanged until Cancel or Confirm.

6. **Vietnamese Talisman locks still contain English.** Source verified. The third row of 24 exercises the level lock. With VI selected, the equivalent output combines “Đã khóa” with “Requires Way of Talismans L1.” Only the prefix is localized (`assets/l10n/ui/vi.po:13621–13622`, `query_talismans.gd:629–643`, `talisman_screen.gd:1594–1605`). Pattern names, sourcing hints and treasure descriptions also contain English literals and the old English realm ladder (`query_talismans.gd:688–732`, `talisman_screen.gd:2009–2031`). Resolve these through the same provider as the payloads. Switch EN→VI with the same session and assert all three lock states and both pattern kinds. Catalog parity cannot see these literals.

### P3

1. **Currency and quantity copy.** 27 still says “Tier-2 trades split qty=1 per slot” above the cleaned quantity chip. Use “One item per slot.” The English outsider fee still uses LT (`assets/l10n/ui/en.po:2150–2151,10751–10752`, `province_window.gd:4349`, `abode_screen.gd:3016`). Preserve the controller label LT/RT.
2. **Codex repeats its location clues.** In 12 the same regions appear twice, followed by tile coordinates despite the warning that sites shift. Combine the two lines and clarify whether coordinates are historical. The Seen badge is crisp. The fade crosses the body text, so this frame cannot certify its contrast.
3. **The prose regression checks miss two original strings.** `tools/qa/check_player_prose_tokens.py:31–38` and the forbidden list in `tests/unit/ui/ui_talisman_screen_test.gd` omit `ward_more` and `0-spiritual-power`. I found neither in the current descriptions. Add failing examples for both and require all 12 IDs in each expected locale so a missing sidecar cannot silently reduce coverage.

## Round 2 closure

**Codex — 20 CLOSED, 3 PARTIAL, 0 OPEN** across all 23 IDs carried or raised in Round 2. Status applies to the original behavior. Separate defects at other widths or on adjacent controls are identified above.

| ID | Status | Evidence |
|---|---|---|
| P1-01 | CLOSED | 06–07 fit the compact table, podium, footer and HUD. The intermediate desktop width is P2 item 1. |
| P1-02 | CLOSED | 05 keeps Vitals inside the right edge. The lower values remain below the scroll fold. |
| P1-03 | CLOSED | 31 and 33 show complete two-line hints. 23–26 have clear footers. See P2 item 2 for the top tabs. |
| P1-04 | CLOSED | 25 and `map_screen.gd:10652–10667` agree on Lâm Phong, Nguyên Anh, age 264 and the elder portrait. This closes the fixture discrepancy. Reload remains unobserved. |
| P1-05 | CLOSED | Allowlist restored. Abode section changes refresh guidance at `map_screen.gd:1042–1053,12057–12110`. 33 shows first-Abode guidance. The unchanged four-workshop assertions in `polish_s3a_frontdoor_settings_test.gd:309–319` agree. |
| P2-01 | CLOSED | 04 has continuous portrait coverage through the bottom of the tier-3 frame. |
| P2-02 | CLOSED | 12 shows separate opaque status text. `tests/unit/codex/codex_ui_test.gd:189–191` checks panel fade. |
| P2-03 | CLOSED | `game_query.gd:636–641,2018–2048,2079–2087` propagates named identity and missing-art flags. `barter_window.gd:2508–2526` precedes generic fallback. The added **integration** test checks both striped sockets on supplied rows, not query hydration. 27 is Tier 2. |
| P2-04 | CLOSED | 26 distinguishes 12,261 spendable from 139 locked. Dedicated key at `auction_house.gd:1914–1915`. |
| P2-05 | PARTIAL | All 12 descriptions cleaned, locale in cache key, sidecar text used for search, rows, tips and preview, localized payloads at `query_talismans.gd:75–100,137,245–376,643–702,899–901`. 24 confirms live English. Locks, patterns and one fee remain. |
| P2-06 | CLOSED | 05 has painted Vitals and roots. 24 pairs element art with text. |
| P2-07 | CLOSED | Gap-aware stat grids retained. 04 and 33 fit four tiles, 30 folds to two per row. |
| P2-08 | CLOSED | Shared portrait inputs retained. 05, 07 and 32 consistently show the aged Mạc Quy Khư. |
| P2-09 | CLOSED | `rankings_window.gd:1233–1310` inserts only the next batch before the existing button. Earlier instances survive. All revealed rows remain resident, with no measured frame-time claim. |
| P2-10 | PARTIAL | Single focus stop, Accept, self-link, filtered Jump and first-new-row focus implemented. Visibility during traversal is P2 item 3. |
| P2-11 | CLOSED | 23 fits four bases plus the action. 24 clearly separates effect, requirements, stock and state. |
| P2-12 | CLOSED | `map_screen.gd:7955–7958` no longer posts music. `src/ui/hud/toast_stack.gd:96–106,281–318` coalesces consecutive queued and visible records. No song cards in 23–27. |
| P2-13 | CLOSED | `character_window.gd:391–418` checks signed bonus first. `ui_character_window_test.gd:1000–1064` covers negative, neutral, positive and fallback cases including rendered labels. |
| P2-14 | PARTIAL | Same-ID and Patterns→Draw preserve fields, and Selected is disabled and unfocusable. The name toggle and active tier still need P2 item 4. |
| P3-01 | CLOSED | Portrait mipmaps and vertical sockets retained. 28–29 now show combat and ties. |
| P3-02 | CLOSED | Cached HUD styles and realm early-out retained at `map_screen.gd:3206–3263`. |
| P3-03 | CLOSED | Generic aperture, metadata and fade reset retained at `illustrated.gd:480–507`. |
| P3-04 | CLOSED | 04 fits the nameplate, 05 all five grades, 07 the complete fifth stage. Compact Stage gets 222 px and full tooltip text. 32 fits desktop Realm and Power. |

### Other Round 2 registers

| Reviewer IDs | Status | Cross-check |
|---|---|---|
| Claude R2-P2-01, R2-P2-03 | CLOSED | Music removed and original clipped fields restored. The short podium still elides sect detail with the full subtitle in its tip. |
| Claude R2-P2-02 | PARTIAL | Formula tokens removed. VI lock and pattern strings remain. |
| Claude R2-P3-01, R2-P3-02, R2-P3-06, R2-P3-09 | CLOSED | Matching memorial, stale hourglass, distinct soul crest, clean Stage rule. |
| Claude R2-P3-03 | CLOSED | Locale overlay replaces private data access, repeated string/crest patches removed, direct escrow key, cached history regex and documented memorial fallback. |
| Claude R2-P3-04, R2-P3-05 | PARTIAL | Holder ceiling, scroll-policy opt-out, bottom guards and three-line measurement exist. Horizontal cell budgets and top control collisions remain unchecked. |
| Claude R2-P3-07, R2-P3-08 | PARTIAL | Cleaner Draw footer and Barter chip. Remaining copy and duplicated Codex clues are P3 items 1–2. |
| Swarm P1-R2-1 | CLOSED | The routine music interruption is gone. |
| Swarm P2-R2-1 | PARTIAL | Five grades fit. The last talent values still require scrolling in 05. |
| Swarm P2-R2-2, P2-R2-3, P3-R2-1, P3-R2-2 | CLOSED | Full Sect name, shorter Barter header, clear effect text, painted Talisman art and a width ceiling at `window_host.gd:73–93,634–678`. |
| Swarm P3-R2-3 | OPEN | Optional pure portrait factory remains deferred. No observed rendering failure from the existing attachment helper. |

### Earlier IDs carried in the other two reports

| Reviewer IDs | Status | Cross-check |
|---|---|---|
| Claude UX-P1-01 through UX-P1-04 | CLOSED | Compact columns, Z6 bounds, portrait proportions, two-line teaching and footer clearance hold in the supplied views. |
| Claude UX-P2-01, UX-P2-03, UX-P2-04, UX-P2-07, UX-P2-08, UX-P2-10 | CLOSED | Mipmaps, shared realm resolution, death treatment, four visible Forge choices, Vitals and distinct Barter art. |
| Claude UX-P2-02, UX-P3-04 | PARTIAL | Rings still encode tier by hue, with adjacent crest/text redundancy. Podium numerals and seals distinguish ranks better than the brown fills alone. |
| Claude UX-P2-05, UX-P2-06 | PARTIAL | Barter and workbench examples are clean. The Pattern realm ladder and outsider fee remain. |
| Claude UX-P2-09 | PARTIAL | Fight, Fighter Card, Relationships, Province, Abode, tier 0, desktop and live Draw are represented. Interact, live market provenance, settled-death reload and VI pixels remain unverified. |
| Claude UX-P3-01 through UX-P3-03, UX-P3-05 through UX-P3-10 | CLOSED | HUD gutter and caching, visible side accents, restrained tier-0 crest, motes behind the memorial, generic reset, row faces, podium focus and documented frame assets. Tier-0 is a visual judgment from 31. |
| Swarm P0-1, P1-1 through P1-7, P2-1 through P2-6 | CLOSED | Original compact failures remain resolved in 04–07 and 23–27. The separate top-tab and intermediate-width risks above fall outside those original examples. |

## Visual inspection · all 16 captures

| Capture | Direct observation |
|---|---|
| 04 Sect | Doãn Ngọc Hành fits the plate. The mountain panorama, seal and four facts read as one institution. |
| 05 Character | The amethyst crown frames the elder cleanly. All five purity grades read at a glance. Lower talent and Vitals values fade at the fold. |
| 06 Realm | Five aligned ranks, a distinct player row and a visible stale hourglass. Both lines of guidance clear the frame. |
| 07 Mixed | Complete “Nguyên Anh Đại viên mãn” at rank 5. Second-place affiliation trails off in the compact podium. |
| 12 Codex | Known and Seen remain readable. The repeated site clues compete with the lore. |
| 23 Refining | Four full bases, clear price comparison and an unobstructed Ignite button. First base starts about 31% down the panel. No active hint in this frame. |
| 24 Live Talisman | Fire and shield text clearly distinguish cost from effect. Selected, available and locked states are easy to scan. “Open in Draw Tab” sounds odd inside Draw. |
| 25 Succession | Faded elder, matching epitaph and clear first heir. No stray mote on the prose or song card across Choose Heir. |
| 26 Auction | Bid leader, 315 increment, 6,615 minimum and locked escrow all readable together. |
| 27 Barter | Two full headers. Sword, pill, mirror and manual are distinguishable. The second ask stays visible. |
| 28 Fight + card | The paused card is dense but legible through the close instruction. Side accents survive, though the bright right-side effect competes with the frame. |
| 29 Relationships | The faded sworn sibling and explicit death label contrast with the living mentor below. |
| 30 Province | Open Works wing and exterior handle remain visible. The red eligibility reason wraps inside the panel. |
| 31 Tier-0 HUD | A restrained frame, clear portrait and two uncut hint lines. The tiny blue accent reads as part of the crest. |
| 32 1080p | Full names, eight-digit powers and the right rail fit. Realm repeats within Stage, the first space to reclaim on narrower boards. |
| 33 Abode | The teaching strip overlaps the upper landscape only. Place, presence marker, tabs and planting actions remain clear. |

## Engineering and player feeling

The strongest engineering gains are preserving existing ranking rows, making portrait identity explicit and removing the redundant music notification at its source. The remaining risk is concentrated in transitions and intermediate widths. The reported tests give useful coverage of individual controls. They do not establish which control stays visible, which input reaches a modal or what a mixed-language row actually says.

The world feels cohesive. Recognizing the Sect head across the mountain hall, the combat arena and the fighter card gives the hierarchy a human scale. The best change is the quiet interval between reading Lâm Phong’s epitaph and seeing his child’s name. The eye can now move directly from what was lost to what survives. **Visually close to ready. I would resolve the six P2s before signing off the commit.**
