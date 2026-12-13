# Round-3 Verification Review — Round-2 Fix Pass (UI/UX Waves 1–6 + Realm Frames)

| Field | Value |
|---|---|
| Reviewer | Claude Opus 5.5 (`claude-opus-5-5`), independent headless review |
| Date | 2026-12-13 |
| Scope | Uncommitted tree, `git diff HEAD` against `b8afb5d89`: **47 files, +3328 / −998**. This is cumulative, covering the Round-1 and Round-2 fix passes. |
| Baselines | Round 1 `REVIEW-UIUX-CLAUDE.md` (NEEDS FIXES, 7.5) · Round 2 `REVIEW-UIUX-ROUND2-CLAUDE.md` (PASS WITH MINOR POLISH, 8.4) · Codex R2 (NEEDS FIXES, 7.6) · Swarm R2 (PASS WITH MINOR POLISH) |
| Method | Read-only. **Godot and GdUnit4 were not run.** I inspected all 16 `trirev-r2/*.png` full-frame, plus 2–5× PIL crops of the fight portraits, Fighter-card head, tier-0 HUD, epitaph, Succession crest, Rankings rows, Abode top, Relationships rows and the Refining base list. I compared the frames side by side with `frame_portrait_realm_0..4` and `frame_portrait_hero`, and simulated the realm ring colours for deuteranopia and protanopia (Machado matrices). |
| Coverage | **Diff read in depth:** `toast_stack.gd`; `map_screen.gd` (toast/hint/music/full-overlay docking, Succession fixture); `query_talismans.gd`; `crafting_talismans.json` and its EN sidecar; `window_host.gd` (`_ClampedHolder`); `crawl_ui.gd` (added lines); `codex_ui_test.gd`. **Targeted greps or excerpts:** `character_window.gd` (talent note, linh căn header/labels), `succession_screen.gd` (`_realm_display_name`, Samsara mount), `session_succession.gd` (memorial meta), `rankings_window.gd` (`_show_more_search`), `auction_house.gd` (escrow label), `codex_window.gd` (RegEx cache), `illustrated.gd` (ring colours), `ui_symbols.gd` (window icon map), `talisman_screen.gd` (`select_template`, sourcing drawer), `refining_window.gd` (base rows), `onboarding_hint_banner.gd` (`MAX_MSG_LINES`), `en.po`/`vi.po` (LT and copy scan, new talisman keys), test asserts (removed vs added). **Not read in full:** `talisman_screen.gd`, `barter_window.gd`, `refining_window.gd`, `province_window.gd`, `sect_window.gd`, `fight_screen.gd`, `fighter_card_view.gd`, `relationships_window.gd`. |
| Receipts (as reported, not re-run) | 91/91 UI suites (806 cases) + `codex_ui_test.gd` PASS; `ui_rankings_window_test.gd` 19/19. `crawl_ui` **657/657 · 0 text · 0 layout · 0 runtime · 0 orphan_delta**. `run_l10n_ci.py --skip-godot` PASS (0 violations, 4,227 keys, 100 % VI/EN parity). `check_player_prose_tokens.py` PASS (0 in 108 fields). |
| Evidence tags | **CONFIRMED** = code and pixels agree · **CODE-ONLY** = fixed in code, no capture shows it · **OBSERVED** = seen in a capture, root cause not fully traced · **NOT VERIFIED** = no evidence either way |
| Locale caveat | **All 16 captures are EN.** Every claim about the VI layout or VI copy (3-line hint headroom, VI LT strings, VI talisman prose) is code or `.po` only. |

---

## 1. Headline Verdict

**PASS WITH MINOR POLISH** — **8.9 / 10** (Round 1 **7.5** → Round 2 **8.4** → Round 3 **8.9**). One small fix stands between this build and APPROVED: R3-P2-01.

My Round-2 report set three conditions for APPROVED. All three are met **in pixels**:

1. **The Succession screen is quiet** (`25`). No toast is shown. The "Now playing" emitter is gone from code: `_on_music_track_started` is a no-op. Track titles now live only in the Z1 music widget (`32` shows "Rain Against the Bamboo" inline at 1080p).
2. **The linh căn grades are back in full** (`05`): "94 Cực phẩm · 77.5 Thượng · 73.5 Thượng · 78 Thượng · 87.5 Cực phẩm". The header reads "LINH CĂN · 5-ROOT ×9.0".
3. **The talisman copy is player prose on the live query** (`24`): "hurls a Fire strike at no Spiritual Power cost; damage scales with talisman tier." The payload summaries go through 14 new `ui.talisman.payload_*` keys, which are present in both EN and VI. The VI sidecar descriptions are clean.

**Closure of my 12 Round-2 items:** 9 **CLOSED** (8 CONFIRMED in pixels, 1 code-only) and 3 **PARTIAL**. The partials are R2-P3-05 (the hint is back on workbenches, but its new spot causes R3-P2-01), R2-P3-07 (copy residue) and R2-P3-08 (Codex coordinates).

**Closure of the 10 Round-1 carry-overs (§2b):** 6 CLOSED, 1 CLOSED with a new weakest colour pair (P2-02), 1 CLOSED as by design (P3-05), and 2 PARTIAL (P2-06 LT strings, P2-09 evidence). The Codex and Swarm Round-2 residuals I checked are closed or verified in code (§2c).

**New or remaining:** **0 P0 · 0 P1 · 2 P2 · 12 P3.**
- **R3-P2-01 (regression from the R2-P3-05 fix):** on Refining, the top-docked onboarding hint covers the upper two-thirds of the "4. Natal Bond" tab and blocks clicks there.
  - Several hints are not tied to any screen: unspent Đạo Đồ points, first bottleneck, announced auction. So any of them can fire while Refining is open.
  - The overlap is worked out from the hint and tab positions; no capture shows it.
- **R3-P2-02 (same class as R2-P2-02):** the Pattern Codex cards print an untranslated English "Where to find:" sentence to VI players. The materials drawer also shows "(R2 Water ore)" tokens. The fixture is scrubbed, so the checks never see either.
- **R3-P3-03:** 52 VI msgstrs still print "LT" as currency. This needs a ruling on R-12.

**Scope of the "0 P0/P1" claim.** It covers what I read in depth (Coverage row) and otherwise rests on the reported receipts. `rankings_window.gd`, `talisman_screen.gd`, `character_window.gd`, `barter_window.gd` and the other large window bodies were grepped, not read.

**Why 8.9.** The three emotional and data blockers from Round 2 are gone, and the build looks and feels finished at 720p. Two things hold the score back:
- Two small new P2s: a hint placement and an R-12 leak.
- Immersion residue: raw coordinates in the Codex, "qty=1", "stones fuel", English element names on the Fighter card, and "died" in the friendly-tie green.

Three of the four workbench and market captures (`23`/`26`/`27`) are still `sample_view()` fixtures; only Talisman (`24`) is live. **If R3-P2-01 and R3-P2-02 close, with a Refining + hint capture in VI, I would sign APPROVED at about 9.2.**

---

## 2. Closure Tables

### 2a. My Round-2 findings

| ID | Round-2 issue | Status | Evidence |
|---|---|---|---|
| **R2-P2-01** | "Now playing" toast over full-screen controls and every death | **CLOSED — CONFIRMED** | `map_screen.gd` `_on_music_track_started` is now `pass` with a rationale comment. No toast appears in `23`–`27` or `33`. Hardening: on a full screen, gameplay toasts and hints dock top-centre under `FullScreenTopBar` (`_full_overlay_top_y`, `_layout_bottom_toolbar` full-active branch). `ToastStack` dedupes identical consecutive records (`_record_signature`, in both the deferred queue and the visible top) and gained `clear_toasts()`. `crawl_ui` adds `_audit_full_overlay_clearance` (`full_hint_overlaps_footer` / `full_toast_overlaps_footer`). The dead key `ui.audio.now_playing` remains (R3-P3-08). |
| **R2-P2-02** | Live talisman descriptions carry `U_r[tier]` / `W4_tal`; payload summaries hardcoded in English | **CLOSED — CONFIRMED (EN live) / CODE-ONLY (VI)** | All 12 data `desc`s were rewritten, and `grep U_r\[\|W4_tal\|damage_more\|0-qi` over the data and both sidecars returns nothing. Rows, the preview and the Phù Bảo list use `_talisman_localized_desc` through `resolve_optional_data`. The summaries use 13 `ui.talisman.payload_*` keys through `_loc_t`; all 13 are present in both `en.po` and `vi.po` (counted); VI example: "Hỏa Kích · Uy lực ×{mult} · Không tốn Linh Lực · Hồi {cd} giây". The cache key includes the active locale. The shield-ward prep's `scope: ["ward"]` hits the `"ward"` arm rather than the generic fallback (verified in the data). `24` is a **live query** and shows clean prose. The residue is in the sourcing strings (R3-P2-02). |
| **R2-P2-03** | Clip-everything policy ellipsizes essential data | **CLOSED — CONFIRMED (one lesser case left)** | `05`: all five grades are whole. `04`: the nameplate reads "Doãn Ngọc Hành" in full. `07`: the stage reads "Nguyên Anh Đại viên mãn" in full. `27`: the header reads "THEIR SURPLUS (SELECTED: 1)". **Left:** the 720p podium's sect suffix ("Hóa Thần Đại viên mãn · C…" in `06`, "· …" in `07`). It is non-essential and the 1080p podium (`32`) shows "· Chức Hà Các". See R3-P3-10. |
| **R2-P3-01** | Succession heading "Vô Danh" vs epitaph "Lâm Phong" | **CLOSED — CONFIRMED** | The fixture gained `deceased_name/realm_index/realm_label/age/portrait`. `25` reads "Lâm Phong · Nguyên Anh", with an aged, faded portrait, "Age 264 · Nguyên Anh · +3 Karma" and the tier-3 crest. |
| **R2-P3-02** | Stale power cue was only a numeral-style change | **CLOSED — CONFIRMED** | An hourglass marks stale values in `07`/`32` (table: before the value; podium: after it). The numerals are now consistent. Placement nit: R3-P3-10. |
| **R2-P3-03** | Hygiene: `_strip_check_glyph`, `_clean_lt_text`, `_sync_host_crest`, Succession DI, Auction escrow parse, Codex RegEx | **CLOSED — CODE** | `grep` over `src/ui/windows` finds none of the three helpers or the `grade-elevated` patch. `_realm_display_name` no longer touches `Loc._gd` or `FileAccess`; it takes a `loc_override` and falls back to `HudReadouts.default_loc()`. Auction uses `ui.auction.locked_escrow_label` directly. Codex caches `static var _raw_history_re`. `_last_death_memorial` is still Object meta. That is accepted, since it is cleared on succession and the DB fallback covers reload. |
| **R2-P3-04** | `_ClampedHolder` silently clips; no slot guard | **CLOSED — CODE + receipts** | `max_width_px` caps the reported min width (also Swarm P3-R2-2). Opt-out meta `window_host_keep_scroll_policy`. `crawl_ui` `_audit_window_host_bounds` adds `z6_slot_bottom_overflow`, `z6_overlaps_z3`, `z6_window_bottom_overflow`, `z6_footer_bottom_overflow` and `z6_child_bottom_overflow`, exempting Province's wing. Crawl 657/657 with 0 layout (as reported). `30` confirms Province with the wing open ends at y≈583 inside Z6. |
| **R2-P3-05** | Workbench hints gone; 3-line VI clip | **PARTIAL** | **Fixed:** `_HINT_ALLOWED_FULL_SCREENS = [abode, dao_do, refining, talismans]` is restored; this also resolves Codex P1-05 and the `polish_s3a_frontdoor` conflict. `33`: the Abode hint is docked at top-centre with 2 lines and doesn't touch any footer. `31`: the 2-line map hint is whole. `MAX_MSG_LINES = 3` (VI 3-line headroom is CODE-ONLY). **Regression:** the new top-centre placement covers Refining's tab strip (R3-P2-01). Đạo Đồ, which is also on the allow-list, is **NOT VERIFIED** (no capture). |
| **R2-P3-06** | Succession reused the Đạo Đồ crest | **CLOSED — CONFIRMED** | `WINDOW_ICON_MAP` maps succession, reincarnation and karma to `tp_than_hon`. `25` shows the blue soul-flame. The same glyph also stands for the Thần Hồn attribute (`ui_symbols.gd:155`). That fits death and rebirth and needs no action. |
| **R2-P3-07** | Copy polish | **PARTIAL** | **Fixed:** "Selected" (`24`), "Tiers 0–2" / "Req Lv.1" (`24`), "Qty: 1" chip (`27`). **Still present:** the "Tier-2 trades split qty=1 per slot" subtitle (`27`); "Commit Inscribe (0 seasons)" (`ui.talisman.footer.draw`, not exercised by `24`); "stones fuel" (`ui.refining.r6.burned_fuel/_with_fee`); and "4,832 stones" next to "Saves 3,102 spirit stones" in one frame (`23`). Also "2 Spirit Stones" in Abode (`33`). See R3-P3-04. |
| **R2-P3-08** | Codex "Candidate sites" noise | **PARTIAL** | Typography fixed: the line is now the sibling size (`12`). **Still present:** raw tile coordinates "Bắc Hàn (12, 34) · Tuyết Nguyên (48, 29) · Hàn Sơn (71, 63)"; the line still repeats "Candidate regions" just above it; one entry still has an English gloss ("U Minh Đạo Tích (Nether Dao Vestige)"). The Seen body sits under the scroll fade again, so its contrast is **NOT VERIFIED** in pixels (the test asserts the opaque pill and label). See R3-P3-05. |
| **R2-P3-09** | Stray filigree speck under "Stage" | **CLOSED — CONFIRMED** | `07` crop at 2×: the header rule is clean. |

### 2b. Round-1 carry-overs named in this pass

| ID | Issue | Status | Evidence |
|---|---|---|---|
| **P2-02** | Tier 1/2 CVD ring collision | **CLOSED** (new weakest pair → R3-P3-09) | Tier 1 is now `#2E8B6E` and tier 2 `#E8B848`. The luminance ratio is **2.26:1**; deutan simulation gives (123,120,112) vs (217,196,77), clearly apart. **The weakest pair is now tier 0/1:** bronze `#A68B64` vs deep jade, **1.29:1**, deutan (156,146,101) vs (123,120,112), both grey-olive. Tier 3/4 deutan stays two blues at 1.64:1. The crest and realm text carry the redundancy, so this is P3 (R3-P3-09). There is still no shape cue. |
| **P2-06** | Raw `LT` currency | **PARTIAL** | **EN:** down from 69 to 2. One is legitimate (`ui.barter.switch_tab_ctrl_tab_or_lt_rt`, the gamepad trigger). One is player-facing: `gp.access.outsider_fee` "Outsider Fee: {fee} LT", used live by Abode (`abode_screen.gd:3016`) and Province (`province_window.gd:4349`). **VI: 53 msgstrs contain "LT"; 52 are currency** (the 53rd is the gamepad string) (e.g. `ui.beasts.lt_sn` "{p0} LT/mùa", `ui.char.buy_lt`, `ui.abode.apply_plan_step_s_lt`). R-12 names "200 LT" without a locale qualifier, so either amend R-12 for VI or convert the strings (R3-P3-03). L10n CI parity says nothing about this. |
| **P2-07** | Refining base list too short; chrome ratio | **CLOSED — CONFIRMED** | `23`: 4 base rows are fully visible (Phi Kiếm, Huyền Giáp, Hộ Thân Chung, Linh Giới) using 32 px compact rows and a row-stride-sized list. Panel top to first row is ≈ 180 / 580 px ≈ 31 %, under R-7's 35 %. The CTA "Ignite Furnace · 1 season · 4,832 stones" is fully legible. The inner scroll is still nested (R3-P3-06). |
| **P2-09** | Missing evidence shots | **PARTIAL** (6 of 9 gaps captured) | **Captured:** Fight + Fighter card (`28`), Relationships (`29`), Province with the wing open (`30`), tier-0 HUD + 2-line hint (`31`), 1080p HUD + Rankings (`32`), Abode docked hint (`33`). **Not captured:** Interact; VI locale; a live-session Auction or Barter (`26`/`27` are still fixtures: purse 12,261 vs HUD 30). |
| **P3-04** | #1/#3 medals indistinct | **CLOSED — CONFIRMED** | `07` crop: gold #1, slate #2, rust-red #3 read as three different pills. |
| **P3-05** | Pale-blue gem on the tier-0 HUD crest | **CLOSED — by design (OBSERVED)** | `31` crop: the tier-0 bronze bezel is correct (it matches `frame_portrait_realm_0`). The crest medallion still has a pale-blue core, which reads as a qi swirl. I'd close this as by design. |
| **P3-06** | Samsara motes over the epitaph | **CLOSED — CONFIRMED** | `attach_samsara_backdrop(ground_panel, …)` mounts behind the epitaph and cards. The `25` epitaph crop at 2× has no motes on the glyphs. |
| **AC-CK-19** | Seen-faint assertion lost | **CLOSED — CODE** | `codex_ui_test.gd` asserts `seen_card.self_modulate.a ≈ 0.65`, children at modulate ≥ 0.99, and an opaque seen pill and label. Achievements got the same split. |
| **P1-03** (R1) | Realm frames on all hosts | **CLOSED — now CONFIRMED on all 6 hosts** (Character, Sect, HUD, Fight, Fighter card, Relationships) | `28`: the enemy (Nguyên Anh) fight portrait and the 56×72 Fighter-card socket both carry the tier-3 lapis bezel at 3:4, matching the Sect head in `04`. `29`: the Kết Đan row has the tier-2 cinnabar bezel, and the dead Nguyên Anh sworn sibling is faded as one unit. The player's fight frame (`28`, left) sits under a frost aura and the chain-bound status VFX, so its tier can't be read with confidence from the still. |
| **P1-04** (R1) | Hint toast 2-line clip | **CLOSED — CONFIRMED** | `06`/`07`/`31`: two whole lines with a gutter to Z6 and the Z4 toolbar. |

### 2c. Codex and Swarm Round-2 residuals (spot-checked)

| Source / ID | Issue | Status | Evidence |
|---|---|---|---|
| Codex P1-05 | Abode/Field guidance unreachable | **CLOSED — CONFIRMED** | Allow-list restored; `33` shows the hint inside Abode. |
| Codex P2-13 | Talent penalty shown as a boost | **CLOSED — CODE + tests** | `_compact_talent_note` checks the signed `bonus` first, then `value − base`, then grade rank. New asserts cover "Trung ↓", "Thượng ↑" and plain "Trung", plus live compact tiles. |
| Codex P2-14 | Selecting the current talisman clears the draft | **CLOSED — CODE** | `select_template` returns early on the same id (`talisman_screen.gd:538`). |
| Codex P2-03 | Tier-1 named art missing → false sword | **CLOSED — CODE** | The producer propagates `named` and sets `expected_art_missing` (`game_query.gd:636-641`). The consumer honours it (`barter_window.gd:2508`). No Tier-1 capture. |
| Codex P2-09/P2-10 | Paging rebuilds the list and loses focus; two focus stops per row | **CLOSED — CODE** | `_show_more_search` appends only the new batch at the button index, updates or frees the button, and focuses the first new row. The row name buttons are `FOCUS_NONE` (`rankings_window.gd:764`, `:979`) and the row is `FOCUS_ALL` (`:1071`), so each row is one tab stop. Keyboard flow was not run. |
| Swarm P1-R2-1, P2-R2-1..3 | Toasts, linh căn, nameplate, copy | **CLOSED — CONFIRMED** | See R2-P2-01 / R2-P2-03 / R2-P2-02 above. |
| Swarm P3-R2-2 | `_ClampedHolder` width guard | **CLOSED — CODE** | `max_width_px`. |

---

## 3. Remaining and New Findings

### P0
**None.**

### P1
**None.**

### P2: fix before APPROVED; small and local

#### R3-P2-01 — The top-docked onboarding hint covers Refining's tab strip (regression from the R2-P3-05 fix; geometry inferred from captures, trigger path confirmed in code)
- **Geometry.**
  - On full screens the hint docks at `FullScreenTopBar` bottom + 6 px (`_full_overlay_top_y`). In `33` it occupies x≈360–920, y≈122–177 at 1280×720.
  - In `23` the Refining tab strip sits at y≈157–185. "4. Natal Bond" is at x≈370–490, and "3. Upgrade" ends at x≈365.
  - The hint therefore covers the top two-thirds of "4. Natal Bond" and grazes "3. Upgrade".
  - No override sets the banner root's mouse filter, so the `PanelContainer` default `MOUSE_FILTER_STOP` applies, and the message label is `STOP` explicitly (`onboarding_hint_banner.gd:122`). The covered area does not take clicks.
- **The hint does fire there.** `refining` is in `_HINT_ALLOWED_FULL_SCREENS`. Several hints in `advisor_focus.gd` `onboarding_trigger_active` don't depend on which screen is open:
  - `hint_first_dao_do_point` fires whenever `tree_points > 0`; it is the hint visible in `06`/`07`/`31`.
  - `hint_first_bottleneck` fires at any bottleneck.
  - `hint_first_market_auction` fires on any announced auction.
  - So a player with unspent Đạo Đồ points meets it on Refining, up to `hint_max_shows` (3) times until they press "Got it".
- **VI makes it worse.** A 3-line VI hint (≈ +20 px, `MAX_MSG_LINES = 3`) would also reach the Refining facility strip (y≈190–207) and the Talisman facility strip (y≈182–210).
- **Đạo Đồ is NOT VERIFIED** (no capture). The unspent-points hint saying "Open Đạo Đồ (D)" *on* Đạo Đồ is also redundant there.
- **Why P2 and not P3:** it is persistent until dismissed, it blocks input on navigation, and this pass introduced it. It is not P1, because it is one click to dismiss, nothing is lost, and the bottom commit bars stay clear.
- **Fix (any one):**
  - Give allowed workbenches a reserved top band.
  - Or dock the hint inside the full screen's header row, to the right of the title.
  - Or, on full screens, suppress hints whose trigger has nothing to do with that screen (`hint_first_dao_do_point` on Refining or Talisman).
- **Then:** extend `_audit_full_overlay_clearance` so that it fails on any intersection with a visible `Button` or tab strip, not only the 85 px footer band. Capture Refining + hint at 720p, in EN and VI.

#### R3-P2-02 — Talisman sourcing text is untranslated English with internal tier tokens; the fixture hides it (same class as R2-P2-02; pre-existing)
- **Where it shows.**
  - `talisman_screen.gd:2030` prints `ui.talisman.pat.where_to_find` + `pd.sourcing_hint` **inline on every Pattern Codex card**, not in a collapsed drawer.
  - The live value is hardcoded English in `query_talismans.gd`, e.g. "Sect pavilions, high-tier auctions, and ruin vaults." in the Phù Bảo/pattern rows.
  - The material sourcing drawer (`:2646`) shows strings from `query_talismans.gd:24-36`, such as "…northern markets (**R2 Water ore**)" and "(**R3 Wood**)".
- **Impact.** VI players get an English sentence under a Vietnamese label. EN players get rarity tokens. Both break R-12.
- **Why the checks miss it.** The fixture (`talisman_screen.gd:3430-3450`) is scrubbed, and `check_player_prose_tokens.py` only scans data fields.
- **Fix.** Move the strings to `ui.talisman.sourcing.*` keys in EN and VI, and drop the "(R2 … ore)" tokens. Point the prose-token checker at `sourcing_hint` literals in `src/gameplay/session/query_*.gd`.
- **P2 rather than P3.** R2-P2-02 was graded P2 for the same leak on the same screen, and this one sits inline on a primary tab card.

### P3: polish and hardening, none blocking commit

- **R3-P3-03 — 52 VI currency msgstrs and 1 EN msgstr still say "LT" (P2-06 residue).**
  - EN: `gp.access.outsider_fee` (Abode, Province).
  - VI: Beasts, Character, Abode and others.
  - Decide whether "LT" is an acceptable native VI abbreviation and write that into R-12, or convert the strings to "linh thạch" with the pip and number.
- **R3-P3-04 — Copy residue:**
  - "Tier-2 trades split qty=1 per slot" (`27`), plus `ui.market.*qty=1*`.
  - "(0 seasons)" suffixes on the Talisman footer and Learn buttons, and on Beasts toggles. A zero-cost note reads better as "instant".
  - "stones fuel" (Refining).
  - "stones", "spirit stones" and "Spirit Stones" mixed across `23`/`33`.
  - "0/0 Jewellery" as the stat cell of a zero-stat jewellery base (`23`). It is cryptic; "No combat stats" would read better.
- **R3-P3-05 — Codex secret entries** (`12`):
  - Raw tile coordinates, and the "Candidate sites" line that repeats "Candidate regions".
  - One entry has an English gloss and the other doesn't.
  - **Fix:** drop the coordinates (or show them only in debug) and merge the two lines.
- **R3-P3-06 — Refining nested scroll** (`23`):
  - Two scrollbars sit side by side at x≈1218 and x≈1232.
  - The search placeholder is clipped to "Search bases… (Ctrl+F" (R-6).
  - **Fix:** shorten the placeholder in compact mode, e.g. "Search… (Ctrl+F)".
- **R3-P3-07 — Abode "SPIRIT FIELD · PLOTS" header has a pale blue-grey outline box** (`33`, OBSERVED). It looks like a focus ring or an empty frame, and no other section header has one. Trace it and remove it if unintended.
- **R3-P3-08 — Music:**
  - `ui.audio.now_playing` is now a dead key in `en.po`/`vi.po`.
  - At 720p the collapsed widget shows no title, so a track change is only discoverable by hover. That is acceptable, but consider a 2 s title flash *inside the widget*.
  - No test asserts that `music_track_started` pushes no toast. Add one, because this regressed silently once.
- **R3-P3-09 — Ring CVD:**
  - The weakest pair is now tier 0/1 (1.29:1 luminance, grey-olive under deutan).
  - Tiers 3/4 stay two blues under deutan.
  - Lighten tier 0 toward mist-slate, or add a ring-weight or notch cue for tiers ≥ 3.
- **R3-P3-10 — Rankings micro:**
  - The 720p podium sect suffix is ellipsized to "· C…" / "· …" (`06`/`07`). Drop the suffix in compact mode rather than ellipsizing it.
  - The hourglass sits *before* the value in rows and *after* it on the podium. Pick one side.
- **R3-P3-11 — Fight and Fighter card copy** (`28`):
  - The linh căn line uses English element names ("Earth 93 · Metal 84.5"), while Character uses Hán-Việt (Mộc/Hỏa/Thổ/Kim/Thủy). Pick one convention per the terminology rule.
  - "laid 100 %" vs "Six Harmonies · 100%": the percent spacing differs.
  - "Ward 806 pts · ×1.00 · drain 0" reads as debug.
  - The chain-bound status VFX covers the lower third of both realm frames. `fight_vfx_layer.gd` is not in the diff, so this is pre-existing.
- **R3-P3-12 — Relationships:** "Close +80 · died" (`29`) prints the death in the friendly-tie green, as a lowercase suffix. Show it as a muted-ink "† died yr N" chip.
- **R3-P3-13 — Test hygiene:**
  - `assert_eq(p_compact.custom_minimum_size.y, CharacterWindow.PORTRAIT_H_COMPACT, …)` compares the code with itself.
  - No 3:4 aspect assertion for the Character socket replaced the removed `PORTRAIT_H_COMPACT ≤ 100` and `96 px` guards. Add a `w/h ≈ 0.78 ± 0.03` assert.
- **R3-P3-14 — Succession realm names under zh_CN (CODE-ONLY):**
  - `succession_screen.gd` `_realm_display_name` always loads the **`vi`** `cultivation_realms` overlay for the canonical Hán-Việt name. It falls back to `realm.N` only when the VI record is missing.
  - That is correct for EN and VI per the terminology rule. Under zh_CN, though, the epitaph meta would show Vietnamese "Nguyên Anh" rather than 元婴.
  - Confirm that this is the intended zh_CN policy. If it isn't, select the overlay by `active_locale()` for zh_CN.

### Evidence notes (not findings)
- **Power mismatch:** `06`/`07` show HUD power "~1.0M" while the Rankings line says "power ~19" for the same player. This is **likely** a shot-harness artefact: the HUD realm appears forced over a tier-0 save, and `31` shows "19". I didn't trace it.
- **Codex year:** "First recorded: Year 1242" while the clock says year 1200 (`12`). This is valid, because the Codex is cross-playthrough profile memory.

---

## 4. Player Feeling ("the feeling")

**Material warmth.** Rosewood title bars, brass rivets and parchment wells now hold from the map (`31`) through every Z6 window and all four workbenches. The Refining bench (`23`) is the most improved feel this round. Four forge bases stand in a proper rack, the ivory-on-cinnabar "Ignite Furnace · 1 season · 4,832 stones" is legible, and the facility strip reads like the bench itself rather than a settings panel. The Talisman desk (`24`) now reads like a calligrapher's catalogue: painted slips, plain-language effects, one gilt "Selected".

**Realm reverence.** This is now proven on every host, not only on Character and Sect:
- The Nguyên Anh lapis bezel is consistent from the Sect head (`04`) to the fight portrait and the Fighter-card socket (`28`).
- The amethyst Hóa Thần crown frames an aged face in `05`.
- In the rankings, the violet rings over the sapphire ones make the summit visible at a glance, at both 720p and 1080p (`32`).
- The tier-0 HUD's plain bronze (`31`) makes every later bezel feel earned. A Luyện Khí cultivator looks humble and a Hóa Thần looks sovereign, which is the point.

**Emotional stillness on Succession** (`25`). This is the change that matters most and it has landed. The screen is now silent apart from the music itself. The faded, frost-haired portrait of Lâm Phong sits on the dark plaque. The heading and epitaph finally name the same man, and no motes drift across the words. The heir card stands clear with one quiet "Choose Heir". It now reads as a memorial rather than a system screen. The Samsara soul-flame crest also suits the moment better than the skill-tree glyph did.

**Immersion and calm.** At 720p nothing overflows, nothing wraps mid-token where it matters, and nothing pops over a decision. The Auction (`26`) is still the best-composed screen in the game: one gilt bid button, legible rival seals, and a purse/escrow split that no longer tricks the eye. The immersion breaks that remain are small debug-isms the player only meets on a second look: tile coordinates in the Codex, "qty=1", "(R2 Water ore)" in a drawer, "died" in friendly green.

**Does it earn APPROVED?** Not quite. The *feeling* is there; I'd play this build. Two things hold it back:
- The pass that rescued Succession also moved the onboarding hint onto Refining's tabs.
- A Vietnamese player opening the Pattern Codex still reads an English "where to find" line.

Both are small, local fixes.

**Commit readiness.** **This is safe to commit as a checkpoint.**
- The tree is strictly better than `HEAD` and than Round 2 on every axis I checked, with no P0 or P1 found.
- The receipts are green (91/91 UI suites, crawl 657/657 with 0 findings, l10n and prose checks PASS), as reported.

**Recommended order:**
1. Fix **R3-P2-01**. The cheapest option is to suppress hints unrelated to the open screen while on a workbench.
2. Fix **R3-P2-02**, the `ui.talisman.sourcing.*` keys.
3. Capture Refining + hint in VI and the Pattern Codex in VI. That closes both, and I would expect **APPROVED at about 9.2**.
4. Fold the P3 list into one polish story. Record the R-12 ruling on VI "LT" (R3-P3-03) in `UIUX-NEW-RULESET.md`.
5. Before a release candidate, retake `23`/`26`/`27` from a live session and add one VI pass of the 16-shot set.
