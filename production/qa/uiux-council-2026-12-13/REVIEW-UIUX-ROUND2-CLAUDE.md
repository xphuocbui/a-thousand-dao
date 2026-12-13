# Round-2 Verification Review — Tri-Review Fix Pass (UI/UX Waves 1–6 + Realm Frames)

| Field | Value |
|---|---|
| Reviewer | Claude Opus 5.5 (`claude-opus-5-5`, high), independent review sub-agent, headless |
| Date | 2026-12-13 |
| Scope | Uncommitted fix pass, `git diff HEAD` against `b8afb5d89`: 37 files, +2118 / −794 |
| Baseline | Round-1 report `production/qa/uiux-council-2026-12-13/REVIEW-UIUX-CLAUDE.md` (NEEDS FIXES, 7.5/10) |
| Method | Read-only. I read the diff and the source around it, inspected all 10 `trirev-after/*.png` at 1280×720 (full frames plus 2–4× PIL crops), viewed `frame_portrait_realm_4.png`, and measured the alpha aperture of all five frames. **Godot and GdUnit4 were not run.** Test results are therefore not claimed; only the test *diff* was read. |
| Coverage | **Diff read in depth:** `map_screen.gd`, `onboarding_hint_banner.gd`, `window_host.gd`, `illustrated.gd`, `ui_symbols.gd`, `game_query.gd`, `session_succession.gd`, `succession_screen.gd`, `codex_window.gd`, `relationships_window.gd` (frame/socket part), `art-bible.md`, the 6 frame `.import` files, `tests/**`. **Targeted greps or skims:** `rankings_window.gd`, `character_window.gd`, `sect_window.gd`, `fighter_card_view.gd`, `fight_screen.gd` (resolver and portrait-frame region only), `province_window.gd`, `abode_screen.gd`, `auction_house.gd`, `en.po`/`vi.po` (changed msgstrs, msgid parity). **Added-line skims (`^+`), not full reads:** `refining_window.gd`, `talisman_screen.gd`, `barter_window.gd`; `rankings_window.gd` was grepped and its new test read in full. **For comparison:** Round-1 `realm-frames/05`. |
| Evidence tags | **CONFIRMED** = code and pixels agree · **CODE-ONLY** = fixed in code, no retained screenshot shows it · **OBSERVED** = visible in a screenshot, root cause not fully traced · **NOT VERIFIED** = no evidence either way |

---

## 1. Executive Verdict

**PASS WITH MINOR POLISH.** Updated score: **8.4 / 10** (Round 1: 7.5).

**What closed.** All four Round-1 P1s are closed in code.
- Three are confirmed in pixels at the 1280×720 floor: rankings columns (P1-01), the Z6 overflow (P1-02), and the 3:4 realm frames on Character, Sect and HUD (P1-03).
- The hint-toast fix (P1-04) is **code-only**. None of the 10 new shots shows an onboarding hint, so the 2-line fix cannot be seen.
- The realm-frame plumbing is now sound: one resolver, `-1` → neutral hero frame, a `faded` parameter, mipmaps, and an art-bible table. It is the best-engineered part of the pass.

**Why not APPROVED.**
1. **The "Now playing" music toast now does what P1-04 did.** It sits on Refining, Talisman, Succession, Auction and Barter controls (shots 23–27). On Succession it is guaranteed on every death, because the elegy track is pre-queued (R2-P2-01).
2. **The new clip-and-ellipsis policy removes essential data in places.** The worst case is the Character linh căn grades (R2-P2-03).
3. **Live talisman descriptions still carry formula tokens** (`U_r[tier]`, `W4_tal`, `c=%.1f`). The scrubbed fixture hides this (R2-P2-02).
4. **Round-1 P2-09 (evidence gaps) is still open.** Fight, Fighter card, Relationships, Interact, Province, Abode, the 1080p HUD and a live Auction/Barter still have no post-fix capture, so P1-03 is visually confirmed on only 3 of its 6 hosts.

The "no P0/P1" claim covers what I read in depth plus the added-line skims of Refining, Talisman, Barter and Rankings; it does not cover full reads of those four bodies. None of these is P0 or P1: the toast lasts 3 s and is click-through (`toast_stack.gd:56`, `MOUSE_FILTER_IGNORE`). Each fix is small and local.

**Round-1 closure: 16 closed · 6 partial · 2 open** (of 24). See §2.

---

## 2. Round-1 Closure Table

| ID | Round-1 issue | Status | Evidence |
|---|---|---|---|
| UX-P1-01 | Vấn Đỉnh Bảng columns clipped and drifting | **Closed — CONFIRMED** | `07`: header `# · Name · Stage · Power · Change · Fights` with every column present and aligned. The realm text column is gone and the crest sits in front of Stage. Name and cells use `clip_text` + ellipsis + `AUTOWRAP_OFF`. Stale state is shown as muted ink, not a ` (stale)` suffix. New test `test_compact_top_720p_no_realm_col_stale_power_podium_dedupe_jump_and_pagination` asserts 7 header/row children, a fixed-column budget ≤ 520 px, clip and no-wrap. It does **not** assert per-column x alignment as suggested; that is acceptable because the pixels align. |
| UX-P1-02 | Rankings window overflows Z6 and covers the HUD | **Closed — CONFIRMED** | `07`: the window ends at y≈585, the `Character ›` footer is visible, and the Z3 portrait is unobscured. Fixed by `_ClampedHolder` (`window_host.gd:70-85`), which reports zero min-height and fits children to the slot. `first_focus()` now targets search, so the podium stays at scroll 0 (test-asserted). Hardening notes are in R2-P3-04. |
| UX-P1-03 | Realm frames stretched on non-3:4 hosts | **Closed — CONFIRMED on 3 hosts, CODE-ONLY on 3** | Pixels: Character 92 px wide in a 3:4 socket (`05`, crown and lotus intact), Sect head 90×110 (`04`, lapis tier-3 bezel crisp), HUD 76×94 (`05`, tier-4 crown intact). Code only: Fighter card 56×72 (`fighter_card_view.gd`), Relationships hero socket `px × 1.28` (`relationships_window.gd`). There is no screenshot of those, or of the fight portrait. |
| UX-P1-04 | Hint toast clips line 2 and covers workbench footers | **Closed — CODE-ONLY** | `COMPACT_MAX_MSG_HEIGHT` 34→46 plus a measured `_max_msg_height = max(cap, 2·line_h+4)`, so 2 lines fit. Every full screen now suppresses the hint (`map_screen.gd:12014`). **No hint appears in any of the 10 shots, so this is not visually verified.** Round-1 `realm-frames/05` showed the Đạo Đồ hint over the Character window, and the new `05` (same window) shows none. Z6 windows other than Auction/Wiki still allow hints, and `map_shot_harness.gd` is unchanged, so **the cause of the absence is untraced: it could be dismissed-hint profile state or a regression.** The same class of defect came back through a different toast (R2-P2-01). |
| UX-P2-01 | Frames minified without mipmaps | **Closed — CONFIRMED** | `mipmaps/generate=true` on `frame_portrait_realm_0..4` and `frame_portrait_hero`. Table rows now use round `RowPortraitMedallion`s instead of the 320×426 bezel at 30×38, which removes the speckle at its source (`07` crop is clean). |
| UX-P2-02 | Tiers indistinct at ≤ 44 px and under CVD | **Partial** | Tier 4 ring moved from gold `#E8C96A` to amethyst `#C9A4FF`, so tiers 2 and 4 no longer collide; the violet ring reads clearly in `07`. Still missing: a shape cue (notches or crest growth), and tier 1 jade `#43AD8B` vs tier 2 amber `#E8A838` remains a deutan risk. The crest or realm text next to it is still the redundancy. |
| UX-P2-03 | Seven duplicated realm resolvers, unknown → bronze | **Closed — CONFIRMED (code)** | `UiSymbols.realm_index_of()` (`ui_symbols.gd:391-441`) returns `-1` when unknown. Every resolver delegates to it (Fight, Fighter card, Character, Rankings, Relationships, Sect, Succession, Barter). `GameQuery.character()` and `person()` now emit `realm_index`. The level-threshold fallback is deleted, and the fight-level realm fallback is gone. |
| UX-P2-04 | Dead cultivators handled three ways | **Closed — CONFIRMED** | `attach_realm_portrait_frame(..., faded)` tints the aperture clip and the overlay together. Character passes `dead`, Relationships `is_dead`, Succession `not is_asc`. In `25` the memorial portrait and bezel are faded as one. |
| UX-P2-05 | Mixed realm-name languages, `FALLBACK_REALMS`, raw `new` | **Partial** | Fixed: Succession epitaph reads "Nguyên Anh" (`25`). Auction bidders read "Kết Đan / Nguyên Anh" (`26`); that is a fixture-literal edit, but the live path also uses `gd.realm_label` (`query_market.gd:838-839`, CODE). Also fixed: `FALLBACK_REALMS` is deleted, `new` → `ui.rank.new_short` (vi "mới"). Remaining: the Barter fixture title still reads "(Core Formation · Sword Elder)" (`27`; `barter_window.gd:2680`, fixture). `realm.N` in `en.po` is still the English ladder, used by `_realm_display_name` as its last fallback. |
| UX-P2-06 | Raw `LT` currency in workbenches | **Partial** | Fixed in the Refining and Talisman msgstrs (`23`/`24` now read "stones"). However, **69 currency `LT` msgstrs remain** in `en.po` (Market, Abode upkeep, Story budgets, Bounties, etc.) and R-12 was not amended. Wording is also mixed ("stones" vs "spirit stones"), and the amounts are text rather than Auction's pip + number. |
| UX-P2-07 | Refining top chrome > 35%, duplicate lock reason | **Partial** | Two measures, both in `23`. Non-scrolling chrome (tabs plus facility strip) is ≈ 20% of the panel. With Round 1's yardstick, panel top to first list row (y≈125→350 of 585 px), it is **≈ 38%, still over R-7**. The lock reason now sits only in the footer, with the CTA reading "…(Locked)". The base list is a **nested scroll inside the outer scroll, capped at 108 px in compact mode** (`refining_window.gd:1837-1840`). It therefore shows 3 rows plus a sliver, below R-7's 4–6 guaranteed rows. The CTA label is hidden by the music toast, so its text cannot be fully verified. |
| UX-P2-08 | Character at Hóa Thần clips Vitals | **Closed — CONFIRMED** | `05`: Vitals fold to 2 columns with compact numbers (`3.3M`, `1.1M / 1.1M`); nothing is cut. *(The width came out of the linh căn column, which now ellipsizes its grades. That is a regression: R2-P2-03.)* |
| UX-P2-09 | Evidence gaps | **Open** | Fight frames now need `info.realm_index` (set only conditionally: `fight_screen.gd:8600`, `:9867`) or parseable realm text; otherwise they fall back to the neutral hero frame. That is correct by design but unobserved. No new captures of Fight, Fighter card, Relationships, Interact, Province, Abode, the 1080p HUD, or a live-session Auction/Barter. `23`/`24`/`26`/`27` are still `sample_view()` fixtures, and the Talisman fixture hides the live copy defect (R2-P2-02). |
| UX-P2-10 | Barter: one glyph for four goods | **Closed — fixture pixels + CODE-ONLY live** | `27`: distinct painted icons (sword, pill, mirror, manual), but the fixture's item list also changed, so these are fixture pixels. The live path now fills `icon`/`kind` through `item_icon()` in `GameQuery.barter_view` and `person_verbs`, and `barter_window._resolve_item_icon_tex` rejects flat `sym_`/`status_` stickers in favour of painted art or a placeholder. There is no live capture. |
| UX-P3-01 | Zero HUD/window gutter | **Closed — CONFIRMED** | Z6 `offset_bottom = -134` and Z3 `offset_top = -126` leave an 8 px gutter, visible in `04`/`05`/`07`. |
| UX-P3-02 | HUD restyle with no early-out | **Closed** | Early-out on `_hud_portrait_realm_index` plus cached styleboxes. Reset on world-ready, session swap and succession. |
| UX-P3-03 | Fight side tint lost under the frame | **Closed (CODE-ONLY)** | `PortraitSideAccent`, a 2 px underline, is added after the frame attaches (`fight_screen.gd:9542-9560`). |
| UX-P3-04 | Podium medal colours collide with tier hues | **Partial** | The #2 pill is now slate, but still reads blue-grey beside the jade #2 podium seal. The #1 (dark gold-brown) and #3 (rust-brown) pills are hard to tell apart (`07` crop). |
| UX-P3-05 | Pale-blue gem on the Luyện Khí HUD crest | **Open / NOT VERIFIED** | `frame_portrait_realm_0.png` is unchanged and no tier-0 HUD shot was retaken. |
| UX-P3-06 | Stray ornaments on the Succession epitaph | **Partial** | The filigree rule now sits cleanly *between* the prose and the meta row. The Samsara mote particles still draw over the epitaph glyphs: one sits on the "H" of "Here", another beside "1388" (`25`, 2× crop). |
| UX-P3-07 | Stale aperture on a `-1` realm | **Closed** | The generic hero aperture is applied in place and `realm_frame_index` meta is cleared (`illustrated.gd:481-506`). |
| UX-P3-08 | Small faces at high tiers | **Closed** | Rows no longer use the bezel. The tier-3 aperture was re-measured; my alpha scan gives (0.106, 0.127, 0.894, 0.892), and the constants sit 1.5–4% under the opaque rail on every side, so there is no gap. |
| UX-P3-09 | Podium not keyboard-reachable | **Closed** | Podium cards are `FOCUS_ALL` with a `ui_accept` handler (`rankings_window.gd:764`), test-asserted. The inner name link is `FOCUS_NONE`, so there is a single tab stop. |
| UX-P3-10 | Art bible missing the realm frames | **Closed** | `art-bible.md` now has a tier → asset → aperture → ring-colour table, with the 3:4 rule and mipmaps. |

---

## 3. Remaining and New Findings (severity-ranked)

### P2: fix before the next release candidate

#### R2-P2-01 — The "Now playing" music toast lands on full-screen controls, guaranteed on every death (CONFIRMED; pre-existing, newly exposed)
- **Evidence:** the `ToastStack` card(s) sit at x≈388–728, y≈522–656 in `23`–`27`. They cover:
  - **Refining (`23`):** the Ignite CTA label.
  - **Talisman (`24`):** the Liệt Hỏa description.
  - **Succession (`25`):** the first heir's realm, age and sect line, the Destiny line and the action bar. These are the cards the player is choosing between.
  - **Auction (`26`):** the bid console's leader name and the escrow line.
  - **Barter (`27`):** the "Thái Ất Kiếm Quyết" ask price.
- **Root cause:**
  1. `_layout_bottom_toolbar` places the toast from Z4's `stack_top` (`map_screen.gd:6364-6372`) even when Z4 is hidden under a full screen, so the toast floats over the full screen's footer region.
  2. `_sync_toast_deferral` (`map_screen.gd:7903-7911`) defers toasts only for fight, tribulation and the menu, not for other full screens.
  3. `_on_music_track_started` (`:7881-7886`) toasts *every* track start. The Succession elegy is pre-queued for every non-ascension succession (`:7846`, `SUCCESSION_ELEGY_TRACK_ID` `:7867`). So whenever music is enabled, a "Now playing: Elegy of Passing Seasons" card appears over the heir choice **at every ordinary death**.
- **Severity:** P2 rather than P1 because it is transient (3 s, `TOAST_SECONDS`) and click-through (`toast_stack.gd:56`). The code dates to `613b0f2cc` (2026-12-02), not this pass; it became visible once the hint banner stopped occupying that slot. Round-1 `realm-frames/05` has the hint in that exact rectangle and no Notice. It belongs to the same R-9 overlay-safe-rect class as Round-1 P1-04.
- **Two stacked cards in 26/27 are a harness artefact:** the Succession shot ran just before. In live play, opening Auction within 3 s of a death is unlikely.
- **Fix:**
  - Don't toast music changes while `_full.visible` or a fight is showing. The top-bar ♪ widget can flash the title instead.
  - Never announce the Succession or Tribulation scored tracks.
  - Dedupe consecutive music toasts.
  - In the shot harness, clear `_toast_stack` before each capture so evidence frames aren't obscured.

#### R2-P2-02 — Live talisman copy carries formula tokens and unlocalized English; the fixture hides it (CONFIRMED in code and data; OBSERVED in `24`)
- **Fixture (`24`):** "launches a **0-spiritual-power** Fire hit scaled on tier anchor". It reads as "a hit with zero power" when the intent is "costs no spiritual power".
- **Live data:** `assets/data/crafting_talismans.json:176` and `:210` say "…scaled on **U_r[tier]**." and "…shield ward (**W4_tal**)."
  - `query_talismans.gd:268`, `:558` and `:592` pass `desc` through unchanged. Grepping `src/` found no sanitiser for `U_r` or `W4_tal`.
  - `_talisman_payload_summary` (`query_talismans.gd:221-236`) hardcodes English strings such as `"0-Qi Fire Strike (c=%.1f, T%d anchor, %.1fs CD)"` and `"0-Qi Shield Ward (S=%.1f W4_tal, …)"`, outside the l10n tables. That breaks R-12 and the "all UI text through loc" rule for VI players.
- The fixture string in `talisman_screen.gd:3317` / `:3338` was hand-scrubbed, so the evidence understates the live defect. This is pre-existing, but it sits on a Wave 6 screen graded in Round 1.
- **Fix:**
  - Rewrite the two data `desc`s as player prose, e.g. "Hurls a Fire strike that costs no spiritual power; scales with talisman tier."
  - Move the payload summaries to `ui.talisman.*` keys, with player-facing labels ("Power ×2.6", "Cooldown 3 s").
  - Add a data-lint for `[A-Z]_[a-z]+\[` and `W\d_` tokens in player-facing `desc` fields.

#### R2-P2-03 — The new clip-everything policy ellipsizes essential data (R-6; CONFIRMED; partly a regression of this pass)
- **Regression proof:** Round-1 `realm-frames/05` showed "94 Cực phẩm / 77.5 Thượng / 87.5 Cực phẩm" in full. The Vitals fix took that width.
- **Essential data lost:** the Character linh căn rows read "94 Cực …", "77.5 Th…", "73.5 Th…" and "78 Thượ…" (`05`). The grade (Cực / Thượng / Trung phẩm) is the information players read that column for, and now only the number survives at 720p.
- **Lesser cases:**
  - Sect head nameplate "Doãn Ngọc Hà…" (`04`). The name is one glyph short, and the full name sits in the header line above.
  - Rankings stage "Nguyên Anh Đại viên …" and podium "Hóa Thần Đại viên mãn · …" (`07`).
  - Barter column header "THEIR UNEQUIPPED SURPLUS (SELE…" (`27`).
- R-6 asks for zero mid-token clipping. An ellipsis is acceptable only for non-essential text with a tooltip.
- **Fix:**
  - Linh căn: render the grade as a short coloured tier chip (e.g. "Cực" / "Thượng"), or move it to a second line under the bar, and keep the full grade in the tooltip.
  - Barter: shorten the header key (e.g. "THEIR SURPLUS (1)").
  - Sect nameplate: allow a 2-line nameplate or 1 px tighter tracking.
  - Rankings stage: abbreviate "Đại viên mãn" to "ĐVM" only in compact mode, with a tooltip.

### P3: nits and hardening

- **R2-P3-01 — The Succession memorial heading contradicts the epitaph** (`25`, OBSERVED).
  - The heading reads "Vô Danh"; the prose reads "Here rests **Lâm Phong** of Băng Tâm Các…".
  - The prose is the hardcoded fixture string (`map_screen.gd:10577`). The fixture has no `deceased_name`, so the heading comes from somewhere else in the open path; I didn't trace where.
  - The live path takes both from the same death snapshot (`session_succession.gd` `_last_death_memorial`), so it should be consistent by construction. The evidence frame still misrepresents the screen.
  - **Fix:** add `deceased_name` / `deceased_realm_index` / `deceased_portrait` to `_succession_fixture()` that match the epitaph.
- **R2-P3-02 — Stale power is a colour-and-font cue only.**
  - `07`: the podium's stale "11.9M" renders in lining numerals while "15.3M" and "11.2M" use old-style figures. It reads as a font glitch rather than a status.
  - The tooltip and a11y name carry "stale", so the information is reachable.
  - **Fix:** add a small hourglass glyph, and keep the numeral style constant.
- **R2-P3-03 — Code hygiene introduced by the pass:**
  - `succession_screen.gd` `_realm_display_name` reads private `Loc._gd` and loads `cultivation_realms.json` directly with `FileAccess` from a UI static. That bypasses GameData and DI.
  - `_sync_host_crest` walks up to `FullScreenHost` and swaps textures by node name plus a `resource_path.contains("/icons/symbols/sym_")` heuristic. That duplicates `UiSymbols.window_icon_id()`, which already resolves `building:` and `item:` ids (`ui_symbols.gd:207-224`). Use one mechanism.
  - `_strip_check_glyph` strips ✓ at runtime even though the `.po` already dropped it, so it is dead code. It is copy-pasted in 4 files (Succession, Talisman, Refining, Barter), and `_sync_host_crest` is copy-pasted in 3. Lift both into one helper, or delete them.
  - `_clean_lt_text` (Talisman, Refining) string-replaces `" LT"` suffixes in already-translated text at runtime. That is a band-aid over the `.po`, and it also risks matching the `LT` gamepad trigger. `refining_window.gd` additionally patches English (`base.replace("grade-elevated", "T2+ grade-elevated")`), which is a no-op for VI. Fix the msgstrs and delete the patches.
  - `auction_house.gd` `_format_locked_escrow_header` parses another loc string to derive a label prefix, though the new key exists.
  - `codex_window.gd` `_looks_like_raw_history_id` compiles a `RegEx` on every call; cache it statically.
  - `_last_death_memorial` is kept as Object meta, outside `to_dict()`. The DB fallback covers reload, but it is hidden state; document it or make it an explicit field.
- **R2-P3-04 — `_ClampedHolder` hardening** (`window_host.gd:70-85`, `:625-632`):
  - Zero min-height plus `clip_contents` means a window that genuinely exceeds the slot is **silently clipped**, for example by losing its footer, instead of failing loudly.
  - Windows with `sync_exterior_chrome` (ProvinceWindow) are exempt from clipping, so their overflow is unbounded.
  - `_sync_holder_layout` forces every window's `scroll` to `SCROLL_MODE_AUTO` with min-height 0 on every show, which overrides any per-window scroll policy.
  - **Fix:** add a `crawl_ui` assertion that each open Z6 window's footer rect stays inside the slot, at 720p and 1080p.
  - Province grew to 796/798 px (432/428 for the wing). There's no shot of it.
- **R2-P3-05 — Onboarding hint trade-offs:**
  - Removing `_HINT_ALLOWED_FULL_SCREENS` means Abode, Đạo Đồ, Refining and Talisman hints never appear *in* their workbench, only after the player leaves. Consider docking them in the full screen's header instead.
  - `_estimate_msg_height` still clamps to 2 lines (`clampi(..., 1, 2)`), so a 3-line VI hint clips. Use one line plus an ellipsis plus a tooltip in compact mode, as Round 1 suggested.
- **R2-P3-06 — Succession now uses the Đạo Đồ window icon** (`WINDOW_ICON_MAP` `succession/reincarnation/karma → win_dao_do`; `25` header). That gives one glyph two meanings, the skill tree and death/rebirth. Paint or pick a karma/samsara crest.
- **R2-P3-07 — Copy polish:**
  - Talisman: lowercase "selected" (`ui.dao_do.selected`), next to "Open in Draw Tab →".
  - Talisman: "T0..T2 · Req Lv.0" and "Commit Inscribe (0 seasons)" (`24`).
  - Barter: `ui.barter.qty_1` msgstr "qty=1" (`27`).
  - Refining: "4,832 stones fuel" (`Resources Burned`).
  - "stones" and "spirit stones" are mixed across one screen.
- **R2-P3-08 — Codex entry noise** (`12`):
  - "Candidate sites: Bắc Hàn (12, 34) · …" repeats the "Candidate regions" line above it, exposes raw tile coordinates, and is set larger than its siblings.
  - One entry shows an English gloss ("U Minh Đạo Tích (Nether Dao Vestige)") while the other doesn't.
  - The seen-entry body contrast is **NOT VERIFIED**: the body is cut by the scroll edge in `12`.
- **R2-P3-09 — A stray filigree tick under the "Stage" column header** (`06`/`07`, x≈385–415, y≈345) looks like a section rule anchored in the wrong place.

### Tests (diff read, not run)
- **Added:** compact Vấn Đỉnh Bảng layout, stale power, podium focus, Jump-to-me, pagination (`ui_rankings_window_test.gd`); row medallion ring index; `realm_index_of` / frame-pair cases (`ui_wave1_primitives_and_way_icons_test.gd`).
- **Removed or loosened:**
  - (a) AC-CK-19 `seen_card.modulate.a ≈ 0.65` (`codex_ui_test.gd`). Faintness has moved to `self_modulate` and the icon alpha, and I didn't confirm a replacement assertion, so "seen = faint" may now be unenforced.
  - (b) Character compact portrait guards (`PORTRAIT_H_COMPACT ≤ 100`, `96 px`). They are superseded by the 92 px-wide 3:4 socket, but no new aspect assertion is visible.
  - (c) Sect "founded yr" NBSP checks, replaced with the new Founded / Yr tile.
  - (d) RowPortraitFrame assertions, replaced with medallion equivalents (fine).
- **Still missing:** Round 1's suggested `crawl_ui` guards (Z6 rect inside the slot; hint/toast rect not intersecting footers). They would have caught R2-P2-01.

---

## 4. Player Feeling ("the feeling")

**Warmth and material.** The carved-rosewood title bars, brass-riveted frames and parchment wells now hold together from the map to every window. The Wave 6 workbenches (`23`/`24`) read like craft benches, not spreadsheets. The facility strip with its forge, element and focus pips feels like stepping up to a furnace. The Auction (`26`) is still the best screen: a quiet turn-stepped floor with legible rival seals and one gold CTA.

**Reverence for the higher realms.** This is the clearest gain since Round 1. The Hóa Thần bezel (`frame_portrait_realm_4.png`) is now amethyst-and-gold with a star crown, tassels and a lotus foot. On the HUD at 76×94 and in the Character sheet it reads as *sovereign*, not just "more gold". The Nguyên Anh lapis bezel on the Sect head (`04`) is crisp. In the rankings, the violet rings on the four Hóa Thần rows above the blue Nguyên Anh ring make the "summit" visible at a glance. With the realm-text column gone, the table breathes.

**Calm vs scannability.** Rankings (`06`/`07`) and Character (`05`) now sit calmly at 720p: no wrap jitter, no runaway window, and the HUD is never buried. The remaining friction is informational. Truncated linh căn grades make the player hover for the one fact they came for (R2-P2-03).

**Emotional weight.**
- The Succession screen has the right bones: the faded memorial bust, a dark plaque, Hán-Việt realm, an elegiac palette and a single cinnabar "Continue as…".
- At the exact moment the player grieves and chooses an heir, a system card pops up saying *"Now playing: Elegy of Passing Seasons"* right on the heir cards. It is like a phone notification at a funeral: the music should be *felt*, not announced. That one change (R2-P2-01) is worth more to the feel of the game than any remaining pixel fix.
- The mote particles drifting through the epitaph glyphs are a smaller break of the same kind.

**Immersion breakers still present:**
- Formula tokens in live talisman text (R2-P2-02).
- Raw coordinates in the Codex.
- "qty=1".
- The English realm in the Barter fixture title.

Each is small, but each one reminds the player they are looking at a debug view of a simulation rather than a cultivator's world.

**Overall:** it now feels like a cohesive, dignified xianxia grand-strategy UI at the floor resolution. Silence the music toast on full screens and at death, restore the linh căn grades and scrub the talisman copy, and I would expect APPROVED at about 9.0 / 10.

---

## 5. Suggested Fix Order

1. R2-P2-01: no music toasts on full screens or fights, never for scored Succession/Tribulation tracks, and toasts cleared in the shot harness.
2. R2-P2-03: linh căn grade chip, then the other ellipses.
3. R2-P2-02: talisman data prose, `ui.talisman.*` keys, and the formula-token lint.
4. Close the Round-1 partials: P2-07 (flatten the nested base list so 4–6 rows show), P2-06 (amend R-12 *or* convert the remaining 69 `LT` msgstrs), P2-05 (Barter fixture), P3-04 and P3-06.
5. **Re-shoot for P2-09** with toasts cleared:
   - Fight and Fighter card at a tier ≥ 2, Relationships, Interact, Province with the wing open
   - the tier-0 HUD (P3-05), 1080p HUD and Rankings
   - a live-session Auction or Barter
   - one map shot with a two-line onboarding hint visible (verifies P1-04)
