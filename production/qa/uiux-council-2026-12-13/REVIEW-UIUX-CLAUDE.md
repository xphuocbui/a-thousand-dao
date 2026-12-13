# Independent UI/UX Review — Waves 1–6 + 5-Tier Realm Portrait Frames

| Field | Value |
|---|---|
| Reviewer | Claude Opus 5.5 (`claude-opus-5-5`, high), independent review sub-agent |
| Date | 2026-12-13 |
| Scope | `67d696da5` (UI/UX Waves 1–6, R-1..R-12, realm frames) + `b8afb5d89` (QA archive); seams with `cc61dd296` |
| Method | Read-only. Code reading, `git show`, rule docs (`.claude/rules/ui-code.md`, the commit's diffs of `design/art/art-bible.md` and `design/ux/interaction-patterns.md`), and pixel inspection of the retained PNGs (full frames plus 2–3× crops). Godot and GdUnit4 were **not** run. |
| Coverage | **Read in depth:** `illustrated.gd` (frame/aperture), `rankings_window.gd`, the realm-frame paths of `map_screen.gd`, `character_window.gd`, `fight_screen.gd`, `fighter_card_view.gd`, `relationships_window.gd` and `succession_screen.gd`, plus `onboarding_hint_banner.gd`. **Targeted greps only:** `refining_window.gd`, `talisman_screen.gd`, `auction_house.gd`, `barter_window.gd`, most of `sect_window.gd` and `succession_screen.gd`, and `game_query.gd`. **Screenshots inspected:** `realm-frames/01-07`, `wave6/23-27`, `wave5/22`, `wave5-1080p/15`; 5 frame PNGs. **Not opened:** `wave5/19-relationships`, `wave5-1080p/02` and `/22`, so those surfaces are not graded here. |
| Evidence tags | **CONFIRMED** = code and pixel evidence agree · **OBSERVED** = visible in a screenshot, root cause not yet proven · **NOT VERIFIED** = no retained screenshot exists |

---

## 1. Executive Verdict

**NEEDS FIXES (scoped).** Overall visual/UX score: **7.5 / 10**.

The art direction is a real step up. The carved-brass and parchment language is consistent across 27+ screens. The five realm frames are attractive, the colours step up clearly by tier, and the HUD frame follows the realm correctly at every tier. Nothing here is a P0: no crash, no state corruption, no data loss in save/load.

PASS WITH POLISH is not supportable, though. Four P1 defects are visible in the commit's own evidence at the 1280×720 floor resolution:

1. **The Vấn Đỉnh Bảng ranking drops its Change and Fights columns** and its columns drift row by row (CONFIRMED in code).
2. **The rankings window grows past its slot** and covers the HUD portrait (OBSERVED).
3. **Realm frames are stretched unevenly** on every host that isn't 3:4, worst on the 136×96 Character Overview (CONFIRMED).
4. **The onboarding Hint toast clips its second line** in 5 of the 12 new evidence frames, and in full-screen workbenches it covers the footer status (CONFIRMED; pre-existing, from `b1889b2f7`).

Each P1 has a small, local fix (§2). After those four fixes and a re-shot I would expect this to clear as PASS WITH POLISH at roughly 8.5/10.

---

## 2. Findings (severity-ranked)

### P1: fix before calling the wave done

#### UX-P1-01 — Vấn Đỉnh Bảng at 720p: Change/Fights columns clipped, Realm/Stage columns drift per row, "Nguyên Anh" wraps (CONFIRMED)
- **Evidence:** `production/qa/evidence/uiux-council-2026-12-13/realm-frames/07-rankings-top-mixed.png`.
  - The header reads `# · Name · Realm · Stage · Power` and ends at the inset's right edge. **Change and Fights are missing**, though they appear in the per-realm view (`06-rankings-realm-medallions.png`).
  - The realm medallion's x position varies per row (≈385 / 335 / 385 / 388 / 388 / 358 px).
  - Stage text starts at different x positions ("Hóa Thần Đại viên mãn" in row 2, "Nguyên Anh Đại viên mãn" in row 7).
  - "Nguyên Anh" wraps to two lines, so row heights alternate between 40 and 50 px and the table loses its rhythm.
- **Root cause:**
  - `src/ui/windows/rankings_window.gd:712-735`: the compact column widths are rank 46 + medal 30 + realm 96 + stage 190 + power 82 + change 54 + fights 44, plus 7 separators of 6 px. That is **584 px before the Name column**.
  - `rankings_window.gd:751-752` inserts the Realm column only for `which == "top"`, so this view alone is about 100 px wider.
  - The Name is an unclipped link `Button` (`:816-822`). Its minimum width is the full text width, about 120–160 px.
  - The Power cell (`:846-850`) has no clip or ellipsis and appends ` (stale)` (`:828`), which adds about 55 px.
  - Each row is its own `HBoxContainer` (`:787`), so any oversized cell takes width from the row it sits in. Columns can't stay aligned across rows.
  - The body scroll is `SCROLL_MODE_SHOW_NEVER` horizontally (`src/ui/windows/game_window.gd:96`), so overflow is clipped silently instead of scrolling. Change and Fights fall off the right edge.
  - The Realm cell is 96 px minus the 20 px lead-icon margin (`:518`). That leaves 76 px, which is narrower than "Nguyên Anh" at row size, so it wraps (`:856`, `AUTOWRAP_WORD_SMART`).
- **Minimal fix:**
  1. In the compact `top` view, drop the Realm *text* column. The Stage text already begins with the realm name ("Nguyên Anh Hậu kỳ"), so move the 16 px realm crest in front of the Stage text.
  2. Give the Name link `clip_text = true`, `text_overrun_behavior = OVERRUN_TRIM_ELLIPSIS` and a fixed `custom_minimum_size.x` (≈ 110 px compact).
  3. Render *stale* as a 12 px glyph with a tooltip, not ` (stale)` text, and give the Power label a fixed width with clipping.
  4. Optional: build the header and rows from one `GridContainer`, or one shared width table plus `clip_text` on every cell, so the columns can never drift.
- **Regression guard:** extend `tests/unit/ui/ui_rankings_window_test.gd` to assert, for `which = "top"` with `compact = true`, that every `Rank_*` row has the same child x positions as `ColumnHead`, and that the last header label's right edge is ≤ the inset width.

#### UX-P1-02 — Rankings window overflows its Z6 slot and covers the HUD portrait (OBSERVED, root cause open)
- **Evidence:** in `07-rankings-top-mixed.png` the window runs from y≈82 to past y=720. There is no bottom frame, the `Character ›` footer bar is gone, and **the Z3 HUD portrait (bottom-left) is hidden behind the window**. In `06-rankings-realm-medallions.png` the same window correctly ends at y≈585.
- **What is known:**
  - `_win` is anchored by `_anchor_z6` with `offset_top = 80` and `offset_bottom = -132` (`src/ui/greybox/map_screen.gd:1176-1182`, `:1848`). Width is set by a later pass from `ui_windows.json` `widths.rankings = 0.62`; that value is unchanged in this commit.
  - In Godot, a Control whose combined minimum size is larger than its anchored rect grows past its anchors (`grow_vertical` END, i.e. downward). So in the `top` state something inside the window reports a minimum height above the ≈508 px slot.
  - The likely suspects are outside the body `ScrollContainer`: the autowrapped `you` header label (`rankings_window.gd:235-239`), which can report a very tall minimum height if laid out at a narrow width during the first pass, and the tools row.
- **Related:** the podium in `07` is scrolled about 30 px off the top of the list. `first_focus()` (`rankings_window.gd:35-37`) focuses the player's row, which here is rank 55 of 55, and the scroll follows focus. The podium cards are also wider than in `06` (≈274 vs ≈234 px), with the third card clipped at the right edge. That is consistent with the horizontal over-constraint in P1-01.
- **What isn't known:** whether the height overflow is a product bug or a harness artefact. No code in the repo references the `realm-frames/07` capture, so the forced state can't be reproduced from source.
- **Minimal fix:**
  1. Instrument: print `GameWindow.get_combined_minimum_size()` and each header child's minimum size in the `top` state at 1280×720, then re-shoot.
  2. Whatever the culprit, clamp Z6: after layout, cap `size.y` at the slot height. Every child except the body scroll should be `SIZE_SHRINK_*`, and wrapped header labels should get `max_lines_visible = 2` or a fixed width.
  3. Add a `crawl_ui` assertion that every open Z6 window's global rect stays within the Z6 slot and never intersects Z3.

#### UX-P1-03 — Realm frames stretch unevenly on every host that isn't 3:4 (CONFIRMED)
- **Evidence:** `realm-frames/01..05` Character Overview crops. The tier-2 to tier-4 crests, the lotus finials and the side scrolls are visibly flattened vertically. Tier 4's crown reads as a squashed band.
- **Root cause:** `src/ui/windows/illustrated.gd:394-395` scales the 320×426 (3:4) frame into any host rect with `EXPAND_IGNORE_SIZE` + `STRETCH_SCALE`. Measured horizontal-to-vertical anisotropy per host:

| Host | Size | Scale x / y | Anisotropy |
|---|---|---|---|
| Character Overview, compact (`character_window.gd:1000-1003`, `minf(pw, 136)` × `_portrait_height()`) | 136×96 | 0.425 / 0.225 | **1.89×** |
| Sect head (`sect_window.gd` banner) | 110×110 | 0.344 / 0.258 | 1.33× |
| Relationships hero socket (`relationships_window.gd:640`, `px+4` square) | square | — | 1.33× |
| Fighter card (`fighter_card_view.gd:190-203`, 64×64 socket) | 64×64 | — | 1.33× |
| HUD (`map_screen.gd` Z3) | ≈90×96 | — | 1.25× |
| Rankings podium / rows | 44×54 / 30×38 | — | ≈1.06× (fine) |

  The non-compact Character branch already keeps a portrait ratio (`roundf(portrait_h * 0.92)`), so this is mainly the 720p path.
- **Rule conflict:** the art bible says portraits sit in their bezel "preserving aspect ratio without cropping crowns or faces" (`design/art/art-bible.md`, Portraits bullet added in this commit).
- **Minimal fix:**
  1. Make every realm-framed host roughly 3:4.
     - For the compact Character Overview, mirror the non-compact branch: about 96 px wide by 128 px tall, or a 0.75 ratio of whatever height `_portrait_height()` allows.
     - For square sockets (Sect, Relationships, Fighter card), use a 3:4 inner socket centred in the square.
  2. Where a host can't be 3:4, size the overlay to the largest 3:4 rect inside the host (`STRETCH_KEEP_ASPECT_CENTERED` with the aperture clip derived from that rect), rather than `STRETCH_SCALE`.
  - A `NinePatchRect` is **not** a drop-in fix. Its patch margins are drawn at source-pixel size, and the measured crests (34–75 px of 426) would not fit 38–96 px hosts without a pre-scaled small texture (see P2-01).

#### UX-P1-04 — Hint toast clips its second line; in full-screen workbenches it covers the footer (CONFIRMED, pre-existing)
- **Evidence:**
  - The second line is cut off in all five frames in which a two-line hint shows: `realm-frames/05`, `06`, `wave6/23`, `24` and `27` (for example "…to unlock permanent Dao marks or side-tree ranks" and "…bid at seasonal auctions").
  - In `wave6/23-refining-window.png` the toast hides the footer status "Needs 120 more structural value (rarity ≥ 2)".
  - In `wave6/24-talisman-screen.png` it hides "Success 55.x% · Commit …", the one number a player needs before committing ink.
- **Root cause (arithmetic):**
  - In compact mode, `_estimate_msg_height` (`src/ui/hud/onboarding_hint_banner.gd:287-314`) allows up to 2 lines at a line height of at least 18 px, which needs 2 × 18 + 2 = **38 px**.
  - The result is clamped to `COMPACT_MAX_MSG_HEIGHT = 34` (`:33`, and again in `_sync_msg_height` `:330`). So **every two-line compact hint clips its second line**, whatever the map-screen layout does. The toast in `05` is about 37 px tall overall, which matches.
  - Secondary: when a window is open at 720p, `map_screen.gd:6321-6322` also caps the banner (`hh = minf(hh, maxf(30.0, 128.0 + h_bottom))`).
  - In overlay mode, `h_bottom = -10.0` (`map_screen.gd:6319`) places the toast over the full-screen footer bar without reserving it.
  - `git blame` dates these lines to `b1889b2f7` (2026-12-12), before this commit. They are still on every new evidence frame, so they are graded here.
- **Minimal fix:**
  1. In compact mode, force one line with an ellipsis, and put the full text in the tooltip and in the Wiki (F1) target.
  2. In overlay mode, dock the toast above the full-screen footer (`h_bottom = -(footer_height + 8)`) or inside the footer's left slot.
  3. Add a `crawl_ui` check: the toast rect must not intersect a footer's `ActionBar` rect.

### P2: fix in the follow-up polish pass

#### UX-P2-01 — Frame textures ask for mipmaps they don't have (CONFIRMED)
- `illustrated.gd:396` sets `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS`, but all five `assets/ui/ornaments/frame_portrait_realm_{0..4}.png.import` files have `mipmaps/generate=false`. The 320×426 art is minified about 10.6× into the 30×38 ranking rows and about 7× into the 44×54 podium, with no mip chain.
- In 2× crops of `06`/`07`, the small frames are speckled, and the tier-3/4 crests read as a noisy blob above the head.
- **Fix:** set `mipmaps/generate=true` on the five frames and on `frame_portrait_hero`, then reimport. Better still, ship a simplified small variant (≤ 64 px tall, no crest filigree, 2-px tier rail) and choose it when the host is ≤ 48 px.

#### UX-P2-02 — Tiers are hard to tell apart at ≤ 44 px and under colour-vision deficiency (CONFIRMED by approximation)
- My check was a NEAREST downscale plus a gamma-space Machado deuteranopia matrix. Treat it as indicative, not a calibrated simulation.
  - At 30×38, tiers 0 (bronze) and 1 (jade) are nearly the same 1–2 px rail.
  - Under the deutan approximation, tier 1 (jade `#43AD8B`) and tier 2 (crimson/amber `#E8A838`) both collapse to olive-gold.
  - Tiers 3 and 4 are both blue/indigo.
- `UiSymbols.portrait_frame_for_realm` (`src/ui/theme/ui_symbols.gd:344-350`) has no colourblind variant. `.claude/rules/ui-code.md` says "Scalable text and colorblind modes are mandatory".
- The medallion ring colours also overlap: tier 2 `#E8A838` and tier 4 `#E8C96A` are both gold (`illustrated.gd:26`, `:28`).
- **Mitigation already present:** rankings rows, Character and HUD also show the realm crest or realm text, so no information is lost. This is a redundancy issue, not a blocker.
- **Fix:** give each tier a shape cue that survives 30 px, such as 1–5 notches on the bottom rail or a crest that grows by tier. Alternatively, below 48 px drop the frame and use the crest alone.

#### UX-P2-03 — Seven duplicated realm-index resolvers, all ending in the Luyện Khí frame when the realm is unknown; hardcoded level thresholds (CONFIRMED)
- **Resolvers:**
  - `rankings_window.gd:473-499` (`return 0`)
  - `fighter_card_view.gd:786-802` (`return 0`)
  - `fight_screen.gd:9527-9546` (`return 0`, after first falling back to the fight-level `realm_index`, so a fighter with no realm data inherits the *fight's* tier)
  - `character_window.gd:262-282` (`return 0`)
  - `succession_screen.gd:1916+` (`return 0`)
  - `sect_window.gd:282` and `relationships_window.gd:576` return −1, but their callers immediately substitute `int(d.get("realm_index", 0))`, which is 0 when absent (`sect_window.gd:1066`, `:1527`; `relationships_window.gd:659`)
- In practice an unknown realm always shows the **bronze Luyện Khí frame**, which misinforms the player. `UiSymbols.portrait_frame_for_realm(-1)` already returns the neutral hero frame; no caller ever passes −1.
- `character_window.gd:273-281` hardcodes level thresholds (11/21/31/41), which breaks the data-driven rule. Whether they match the realm level ranges in data is unverified.
  - The fallback is reachable only when `realm_label` doesn't parse, because `GameQuery.character()` (`game_query.gd:2204-2330`) emits `realm_label` (`:2273`) and `alive` but no top-level `realm_index`. Character frames therefore depend on parsing the label text, which is locale-sensitive.
- **Fix:**
  1. Add `realm_index` to `GameQuery.character()`. This is additive and preserves the ADR-0006 read-only dictionary.
  2. Add one static `UiSymbols.realm_index_of(d: Dictionary) -> int` that returns −1 when unknown, pass −1 through to the frame, and delete the seven copies.
  3. Delete the level-threshold fallback.

#### UX-P2-04 — Dead cultivators are handled three different ways (CONFIRMED)
- Succession fades the frame (`succession_screen.gd:1688-1690`).
- Relationships fades the art but keeps the frame at full gilt (`relationships_window.gd:651-652` vs `:658-662`).
- The Character window applies no fade at all (`character_window.gd:966`, `:1006-1011`). `Illustrated.portrait_frame()` only takes a texture, and `src/ui/portraits/portrait_picker.gd` has no alive/dead handling, so nothing upstream fades it either.
- Only the header text marks a dead person, as "(died)" (`:822`). The portrait itself looks fully alive.
- **Fix:** add a `faded: bool` parameter to `Illustrated.attach_realm_portrait_frame()` that applies the same desaturating modulate to the aperture content and the overlay. Pass `not alive` from all three sites.

#### UX-P2-05 — Realm names mix languages and some strings are hardcoded (R-12; CONFIRMED)
- `assets/l10n/ui/en.po:619-629` translates `realm.N` as "Qi Refining … Nascent Soul". The HUD, Rankings, Character and Sect show Hán-Việt ("Nguyên Anh", "Hóa Thần") in the same EN locale, through `GameData.realm_label`.
- Both conventions appear together:
  - Succession epitaph: "Nascent Soul" (`wave6/25`, through the `realm.N` key in `_realm_display_name`), next to heir rows reading "Luyện Khí Tầng 7".
  - Auction bidders: "Core Formation", "Nascent Soul" (`wave6/26`). **This shot is fixture-only:** these strings are literals in `AuctionHouse.sample_view()` (`auction_house.gd:2280`, `:2287`, `:2307`). The live path needs its own check.
- `succession_screen.gd:1912` hardcodes the English `FALLBACK_REALMS`, which breaks the "all UI text through loc" rule.
- The Rankings Change cell shows the raw literal **`new`** (`rankings_window.gd:937-939` → `:852`), unlocalized for VI players.
- **Fix:** choose one display source for realm names (the HUD and Rankings already use the Hán-Việt `GameData.realm_label`) and route every surface through it. Delete `FALLBACK_REALMS`. Map `"new"` to the existing `ui.rank.new_in_this_list` key, or add a short key.

#### UX-P2-06 — Raw "LT" currency in the Wave 6 workbenches (R-12 wording; CONFIRMED)
- R-12 (`.claude/rules/ui-code.md`) names `200 LT` as a forbidden raw token.
- `wave6/23` shows "135 LT", "155 LT" and "Fuel: 135 LT". `wave6/24` shows "Stones 386 LT" and "Ink 15 LT (386→371)".
  - Both shots are fixtures (`RefiningWindow.sample_view()` at `map_shot_harness.gd:1598`; `TalismanScreen.sample_view()` at `:748`), but the strings come from `en.po` keys.
  - `en.po` has about 100 currency `LT` lines; a handful more are the unrelated `LT/RT` gamepad triggers.
- The Auction House (`wave6/26`) already uses the stone pip plus number, so the two styles disagree.
- **Fix:** format stone amounts through `HudReadouts.stones_text` plus the stone pip everywhere. If "LT" is meant to be the sanctioned abbreviation, amend R-12 instead. Don't leave the rule and the screens disagreeing.

#### UX-P2-07 — Refining workbench breaks the 35% top-chrome ceiling and repeats its lock reason (R-7, R-10; CONFIRMED in fixture)
- R-7 (`design/ux/interaction-patterns.md`, added in this commit) caps non-scrolling top chrome at ≤ 35% of **panel height** at 1280×720, guaranteeing 4–6 list rows. The chrome counted is title bar, sticky status strip, KPI strip, tab bar and search.
- In `wave6/23` the panel runs from y≈120 to y≈712, about 592 px. The base list starts at y≈377, so the chrome is about 257 px, or **≈43%**. The list shows 2.5 rows, the third cut mid-row, and the next section header is clipped at y≈605.
- "Needs 120 more structural value (rarity ≥ 2)" appears twice: inside the disabled Ignite button, where it is itself clipped at "(rarity", and again in the footer. That breaks R-10, single-source state signalling.
- Talisman (`wave6/24`) passes: its list starts at y≈295, about 30%.
- **Fix:**
  - Fold the facility strip and the Khí Đạo XP strip into one 32 px header strip.
  - Put the filter pills on the search row.
  - Keep the lock reason only in the disabled CTA's tooltip plus one compact footer line.

#### UX-P2-08 — Character Overview at Hóa Thần clips mid-token (R-6; CONFIRMED)
- `realm-frames/05-realm4-hoa-than-char.png`:
  - The Vitals tiles are cut at the window's right edge ("Spiritual P…", "Heart dem…").
  - The Thần hồn tile reads "Thiên (base Cực phẩm, Vast-souled" and is clipped.
  - Seven-digit values (3,266,078 / 1.1M) widen the grid beyond its column.
- `01` (Luyện Khí) fits, so this only breaks late-game. It is a dynamic-breakthrough edge case that a Luyện Khí test won't catch.
- **Fix:** use compact number formatting (`3.27M`) in stat tiles above 6 digits, and keep `responsive_stat_grid` folding to 1 column below 2 × `min_tile_w`.

#### UX-P2-09 — Evidence gaps: realm frames on half the wired surfaces have no screenshot (process; CONFIRMED)
- `realm-frames/` covers only Character Overview, Sect and Rankings, all at 720p.
- These have **no post-wiring capture** and are NOT VERIFIED:
  - Interact (136×152)
  - Fight screen portraits (`fight_screen.gd:9550-9565`)
  - Fighter card (`fighter_card_view.gd:203`)
  - Relationships (`relationships_window.gd:661`)
  - Succession heir sockets (25 shows them only at about 60 px)
  - the HUD at 1080p
- `wave5/22-fight-screen.png` shows the same brass frame on both fighters. The wiring does pass a per-fighter realm (`fight_screen.gd:8495-8497`), so the shot was probably captured before it landed, but that is unconfirmed.
- The Wave 6 Talisman, Barter and Auction shots are rendered from `sample_view()` fixtures (`map_shot_harness.gd:748`, `:1034`, `:1056`). They prove layout, not live `GameQuery` wiring.
- `coding-standards.md` requires a retained screenshot of each touched screen.
- **Fix:** add the missing captures, including one live-session Auction or Barter, before closing.

#### UX-P2-10 — Barter fixture uses one generic crossed-swords icon for four unrelated goods (R-4; OBSERVED, fixture)
- In `wave6/27`, "Returning Wake Verse", "Canh Kim Kinh", "Phủ" and "Lạc Thiết" all use the same crossed-swords glyph. Those are a verse, a scripture, a talisman paper and a metal.
- Naming is also mixed: "Returning Wake Verse (Hồi Lưu Thi)" is English-first while the other three are Hán-Việt only.
- Confirm whether the live path resolves painted item icons. If it falls back to the same glyph, that is an R-4 defect.

### P3: nits and hardening

- **UX-P3-01 — Zero clearance between the HUD and an open window.**
  - `_z3.offset_top = -132` (`map_screen.gd:1439`, changed in this commit) equals the Z6 window bottom `offset_bottom = -132` (`:1181`).
  - The window's bottom-left corner flourish touches the HUD frame's top edge (2× crop of `01`).
  - **Fix:** use `-128` with `offset_bottom = -6`, or trim 4 px from the HUD column, to leave a 4 px gutter.
- **UX-P3-02 — HUD realm-frame restyle runs twice per refresh with no early-out.**
  - `_update_hud_portrait_realm_frame` (`map_screen.gd:3195-3209`) creates 3–4 `StyleBoxFlat`s on every call.
  - It is called from both `_refresh_boxes` (`:2498`) and `_set_hud_portrait` (`:3232-3233`).
  - This is event-driven, not per-frame, so it is cheap. Still, early-out when `_portrait.get_meta("realm_frame_index", -1) == realm_index`.
- **UX-P3-03 — Dead code in the fight portrait.**
  - `_make_portrait_frame` tints the panel border toward the side colour (`fight_screen.gd:9559-9563`).
  - `attach_realm_portrait_frame` then replaces the panel stylebox with `StyleBoxEmpty` (`illustrated.gd:407`), so the side cue is lost.
  - Either drop the tint, or move it to a 2 px side-coloured underline below the frame.
- **UX-P3-04 — Podium medal colours collide with realm tier colours.**
  - The #2 silver medal and the "2nd" pill read teal and slate-blue (`06`, 2× crop), close to Trúc Cơ jade and Nguyên Anh blue.
  - Retint silver toward a neutral `#A8B4C0` grey with no hue.
- **UX-P3-05 — The Luyện Khí HUD crest has a pale-blue gem** (3× crop of `01`) that reads like the Nguyên Anh sapphire. Bronze or slate would keep the tier hue story clean.
- **UX-P3-06 — The Succession epitaph card has stray ornaments** (`wave6/25`, OBSERVED).
  - Two faint circular glyphs (x≈393, y≈304 and x≈535, y≈312) and a filigree rule are drawn through the "Year 1388 · Nascent Soul · +3 Karma" line.
  - It looks like a background ornament layered under the meta row. Check its z-order and margins.
- **UX-P3-07 — The aperture goes stale when the realm becomes unknown.**
  - `attach_realm_portrait_frame(host, -1)` after an earlier non-negative call keeps the old `PortraitApertureClip` anchors (`illustrated.gd:402`), so the hero frame sits over a tier-specific aperture.
  - Reset or remove the aperture host on −1.
- **UX-P3-09 — Podium cards can't be reached by keyboard.**
  - Cards are `FOCUS_NONE` (`rankings_window.gd:614`), and the whole-card click is mouse-only `gui_input` (`:645-651`).
  - The name link inside each card is a focusable button, so the action is still reachable. The card's own `accessibility_name` (rank, name, power), however, is never announced on focus.
  - **Fix:** make the card `FOCUS_ALL` and handle `ui_accept`, or move the `accessibility_name` onto the name link.
- **UX-P3-10 — The art bible doesn't document the five realm frames.**
  - The commit's art-bible additions describe only `frame_portrait_hero` and the portrait-socket rules.
  - Add a short table of tier → frame asset → ring colour → aperture, plus the aspect rule from P1-03, so future art passes keep the ladder consistent.
- **UX-P3-08 — Portrait framing shrinks the face at higher tiers.**
  - Tier 4's aperture starts at 15% of the height (`illustrated.gd:36`) against 4% for tier 0.
  - At 30×38 the Hóa Thần face area is about 10 px tall.
  - A top crop that anchors a little lower for tier ≥ 3 (or the P2-01 small variant) keeps faces readable.

---

## 2b. Edge-Case Sweep (task checklist)

| Edge case | Result |
|---|---|
| Dynamic realm breakthrough | **HUD: OK by construction.** `_refresh_boxes` → `_update_hud_portrait_realm_frame` (`map_screen.gd:2498`) re-attaches on every HUD refresh, and `attach_realm_portrait_frame` is idempotent (reuses `PortraitApertureHost`/`Clip`). Windows rebuild on refresh. **Late-game clipping is not OK:** P2-08. |
| Save/load restore | OK by construction: frames are derived from view dictionaries on every build, with no frame state persisted. Not tested at runtime. |
| Missing/placeholder portraits | `Illustrated.framed()` adds `PlaceholderArt.make(...)` when `tex == null` (`illustrated.gd:185-197`). For `PanelContainer` hosts it moves into the aperture clip (`:456`), so the magenta placeholder stays visible inside the realm frame, as required. The HUD sets a placeholder tooltip (`map_screen.gd:3215-3216`) but never clears it once a real portrait arrives (P3-level). |
| Dead / faded cultivators | Inconsistent: P2-04. |
| EN vs VI expansion | **NOT VERIFIED:** every retained shot is EN. VI realm/stage strings are similar in length, but the P1-01 rankings columns have no slack for any expansion. |
| Keyboard / screen reader | Rows carry full `accessibility_name` with `FOCUS_ALL` (`rankings_window.gd:872-895`); the podium doesn't (P3-09). The decorative frame overlays are correctly `MOUSE_FILTER_IGNORE`. |
| Colourblind tiers | P2-02. |
| Performance / reparenting | `attach_realm_portrait_frame` reparents existing `TextureRect` (or all `PanelContainer`) children into the clip only once. Later calls are cheap. The HUD restyle allocates styleboxes per refresh (P3-02), but it is event-driven, not per-frame. |

---

## 3. Ruleset Spot-Check (R-1..R-12)

| Rule | Status | Note |
|---|---|---|
| R-1 Surface-locked ink | Pass in the inspected frames | No ghost bone-on-parchment text seen in 01–07, 23–27 |
| R-2 No stickers/Unicode chrome | Mostly pass | Rankings Change cell still uses `▲▼` glyphs (prose-level; acceptable) |
| R-3 Tab SSOT / cinnabar | Pass | Single cinnabar CTA (End turn); workbench tabs use `tab_strip` styling |
| R-4 Painted entity cards | **Partial** | P2-10 (barter glyph) |
| R-5 Portrait/column lock | Pass at 720p | Sect and Character banner rows match height |
| R-6 Zero mid-token clipping | **Fail** | P1-01, P2-07 (Ignite button), P2-08 |
| R-7 35% top-chrome | **Fail** (Refining ≈43%; Talisman passes at ≈30%) | P2-07 |
| R-8 Dao Way medallions | Not re-audited in depth | No regressions seen |
| R-9 Tooltips / overlay safe-rect | **Fail** (toast vs footer) | P1-04 |
| R-10 Single-source state | **Partial** | P2-07 duplicate lock reason |
| R-11 Ornamental restraint | Pass | Settings rows undecorated |
| R-12 No raw tokens / mixed locale | **Fail** | P2-05, P2-06 |

`.claude/rules/ui-code.md` and `.agents/rules/ui-code.md` match in content; only the frontmatter differs.

---

## 4. What Landed Especially Well (preserve these)

1. **The tier ladder reads as a progression.** Bronze → jade → crimson-gold → lapis → astral ivory-and-indigo, with ornament complexity rising tier by tier (plain rail → corner fretwork → top gem → winged crest → crown and tassels). At 90 px and above it reads immediately, like a Dota-2 medal.
2. **The HUD frame follows the realm correctly at all five tiers.** Crops of 01–05 confirm it, and `_update_hud_portrait_realm_frame` runs on every HUD refresh, so breakthroughs and loads update it.
3. **The aperture-clip design.** Measured per-tier apertures, portrait content clipped inside the bezel, the outer panel cleared so crowns and wings float free, and an idempotent reattach (`illustrated.gd:383-474`). The P1-03 aspect fix fits into this cleanly.
4. **Character Overview and Sect at 720p** (`01`–`04`): the portrait and info columns match height (R-5), the dark-wood nameplate docks under the portrait, and the Thiên phú tiles and linh căn bars are clean and legible.
5. **The Auction House** (`wave6/26`) is the best Wave 6 screen. Stone pips sit inline with numbers, there are clear rival-bidder status chips (LEADING / Active / Passed), a turn-stepped console with no timers, and one primary CTA.
6. **The Rankings per-realm view** (`06`): the medal seals for 1st/2nd/3rd, the framed podium, and the right-aligned Power/Change/Fights columns are the target state the `top` view should be brought back to.
7. **Accessibility basics.** Rows and podium cards carry full `accessibility_name` strings (rank, name, sect, stage, power, change). `_count.accessibility_live = LIVE_POLITE` is set, and the hint banner respects reduced motion.

---

## 5. Suggested Fix Order

1. P1-01 (rankings columns) and P1-02 (Z6 clamp plus instrumented re-shot of `07`). They are the same window and one PR.
2. P1-03 (3:4 hosts / keep-aspect overlay) together with P2-01 (mipmaps), P2-03 (single resolver, −1 → neutral frame) and P2-04 (faded param). All four touch `Illustrated.attach_realm_portrait_frame` and its callers.
3. P1-04 (toast docking and one-line compact mode).
4. P2-05 and P2-06 (one realm-name source, the `new` key, stone formatting), then P2-07 and P2-08.
5. Re-shoot: `07` at 720p and 1080p, Interact 136×152, Fight, Relationships, Succession, a live-session Auction/Barter, and one Hóa Thần Character at 720p (P2-09).
