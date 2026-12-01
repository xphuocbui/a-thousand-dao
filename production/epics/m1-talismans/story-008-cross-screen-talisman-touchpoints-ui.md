# Story 008: Cross-Screen Talisman Touchpoints UI (Combat Pouch, Fight Prep/Screen, Inventory, Breakthrough, Travel, Events)

> **Epic**: Talismans (Phù Lục / Phù Đạo)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/talismans.md` (`#18`, Visual/Audio, UI Requirements §Cross-Screen Touchpoints, `AC-TL-19`) + Approved UX Spec `design/ux/talisman-screen.md` (`§5.7`, `§12–§14`, `AC-UX-TL-08`, `09`, `10`, `11`, `12`, `13`)
**Requirement**: `TR-session-001`, `TR-ui-002`, `TR-ui-001`, `TR-l10n-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0010: String Externalization, Localization, and TextNorm`
**ADR Decision Summary**: All sibling talisman touchpoints (`CombatTab`, Fight Preparation, Fight Screen, `InventoryWindow`, Breakthrough Preview, Travel Focus Comparison, Event Cards) read strictly via `GameQuery` deep copies, dispatch mutations via off-thread `BackgroundCall` `## Action.` hooks (`ADR-0006`), route every tooltip through `TooltipLayer.set_tip()` (`ADR-0005`), and enforce Art Bible tile grammars, WCAG contrast, AccessKit, and clean semantic string constants/formatting helpers ready for mechanical M3 `loc.t()`/`loc.tn()` swap (`ADR-0010`).
**ADR Version**: 2026-11-29 (`ADR-0005`: 2026-11-29; `ADR-0006`: 2026-11-29; `ADR-0010`: 2026-11-29)

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: `ADR-0005` & `ADR-0010` (HIGH risk — 4.5–4.7 post-cutoff): `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE` live regions, `DisplayServer.accessibility_*() == 1` strict checks, 4.6 dual focus, and 4.7 non-antialiased `CanvasItem` line width discipline for Fight Screen chamfered ward borders and Formation bronze rings. `ADR-0006` (MEDIUM risk): zero `GameSession` signal connections and `TooltipLayer.busy` guard during `BackgroundCall`.

**Control Manifest Rules (this layer)**:
- Required: Use `TooltipLayer.set_tip()` exclusively (level-1 tooltip discloses `gap >= 1` *Phù Bảo* `pb_windup`/`qi_cost`/blood-essence risk), consume `GameQuery` deep copies and `result.events`, enforce distinct Inventory vs Combat vs Formation tile grammars with `LinkStyle.style_of("item", r, "wood")` on `#1B120C` frames and `"paper"` on `#E3D4AE` parchment, and honor partitioned `Look-only lock` (locking `CombatTab`/`InventoryWindow`/`Breakthrough` while keeping Event Card and Fight Prep toggles active) (`ADR-0005`, `ADR-0006`, `ADR-0010`).
- Forbidden: Never use Godot built-in `tooltip_text`, never draw `● ● ○` pips on `32–50 px` Combat tiles, Formation nodes, or `116×132` Inventory cards (numeral `2/3` only; `● ● ○` + `2/3` belongs strictly in `Selected` pane / `CombatTab` inspector / tooltips), never add cinnabar second colour onto Combat *Phù Bảo* tiles, never print `"used automatically"` in `InventoryWindow`, and never crush `C2` Board width at `1280×720` (`ADR-0005`, `ADR-0006`, `ADR-0010`).
- Guardrail: Main-thread frame time stays `<= 16.7 ms` (never `> 33 ms`) during Fight Screen `pb_windup` progress playback and `CombatTab` / `InventoryWindow` / `FocusComparison` interaction; tooltip Callables `<= 1 ms`; photosensitivity `<= 3 flashes/s` (`ADR-0005`, `ADR-0006`).

---

## Acceptance Criteria

*From GDD `design/gdd/talismans.md` (`AC-TL-19`) and UX Spec `design/ux/talisman-screen.md` (`AC-UX-TL-08`..`13`), scoped to this story:*

- [x] **AC-1 (`CombatTab` `C1–C5` Pouch & Inspector + Fight Preparation Overlay — `AC-UX-TL-08`, `AC-UX-TL-09`, `AC-TL-19`)**: `CombatTab` (`CharacterWindow`) docks a compact horizontal **Dedicated Talisman Slots (`free_slots[talisman]`)** sub-row (`"Outside Formation"`) under Plain Slots without crushing `C2` Board (`~52%`) at `1280×720`, lists combat talismans and max `1` *Phù Bảo* as click-to-assign cards in `C3` (never drag-only), and expands a collapsible **Guard & *Phù Bảo* Inspector** displaying `Owned / Per-Fight Cap`, 6 guard presets (including `Low Power — Own Spiritual Power <= 50%`) + custom guard editor (capped at 1–2 AND/OR predicates to keep `1280×720` `C3` height bounded), *Phù Bảo* `● ● ○` + `2/3` pips, `gap >= 1` `pb_windup`/`qi_cost`/blood-essence (`50%` shortfall, full-affordability) risk readout, persistent **Blind-Fight Auto-Arm** toggle (default `ON`) with exact 1-line helper `"Applies to Blind fights only; Foreseen & Ambush fights always start SAFE on Fight Preparation."`, and amber `⚠` warning (`#6E4600`/`#E0A040`) whenever *Phù Bảo* has no guard or an always-true guard (`Fight Time >= 0 s`, `Own/Foe Health <= 100%`). Fight Preparation (Foreseen/Ambush only; **ALLOWED** during blocking event; skipped in Blind) initializes 1 Offense + 1 Defense Prep toggle `OFF` (`huyen_thuan_phu` disabled with reason tooltip when no shield-payload ward is slotted) and *Phù Bảo* **Safety Latch** `SAFE` (`SAFE <-> ARMED` with explicit uppercase label + glyph + `gap >= 1` blood-essence risk disclosure). `CombatTab` mutations lock under `Look-only lock`.
- [x] **AC-2 (Fight Screen Playback, Distinct Combat/Formation Tile Grammars, Live Tribulation `run_pb_charges`, & Post-Fight `Talismans Used` — `AC-UX-TL-09`, `AC-UX-TL-10`, `AC-TL-19`)**: Fight Screen displays: (a) `<= 24`-char Blind header badge (`"Blind · Prep OFF"`) + full Combat Log opening Blind notice; (b) distinct Combat tile grammar (`>= 32×32 px` hit targets, `11 px` min Literata tabular corner numerals on `#0B0D10` plate `<= 30%` area, NO `● ● ○` pips): elementless `kim_cuong` in Physical bone-grey `#BFB39A` inside chamfered double-line Ward frame + stacked-bar shield badge, `than_hanh` in antique bronze `#B08D57` + top-left diamond utility mark, *Phù Bảo* as strictly interior-only monochrome hanging imperial-seal banner + embossed crest (zero border protrusion, `0`-alpha border, NO cinnabar second colour); (c) Formation bronze rings dimming to `"empty"` when unarmed (`SAFE`/`blind_auto_arm == false`) or exhausted; (d) live `STATUS`-row **`pb_windup` progress bar** + remaining seconds + hover cost/interrupt tooltip, Combat Log lines for channel-start (`qi_paid`/`hp_blood`) and mid-channel interrupt (`qi_paid`/`hp_blood` unrefunded, `pb_ready_cd` reset), and labelled floating **`"-N Blood-Essence"`** over the health bar; (e) live multi-wave Heavenly Tribulation `run_remaining[slot]` and **`run_pb_charges`** counters; and (f) Post-Fight **`Talismans Used`** summary reporting fired slips, `p_keep` preserved units, *Phù Bảo* charges (`3/3 -> 2/3`), `Blood-Essence paid: N HP` (when `> 0`), burn-to-ash alert at `0/3`, and all 8 exact non-fire reasons (`Safety Latch SAFE`, `Blind Auto-Arm OFF`, `Readiness timer not elapsed`, `Guard not met`, `Blocked by Curse (Silence / Charmed / Sleep)`, `Insufficient Spiritual Power / Health for Blood-Essence`, `Interrupted during windup`, `Stock exhausted`).
- [x] **AC-3 (`InventoryWindow`, Breakthrough Preview, Travel Focus Comparison, & In-Context Event Cards — `AC-UX-TL-08`, `AC-UX-TL-09`, `AC-UX-TL-10`, `AC-TL-19`)**: `InventoryWindow` renders the **Talismans (*Phù Lục*)** parchment inset with `64 px` rarity-framed tiles (`LinkStyle.style_of("item", r, "wood")` on `#1B120C`) on `116×132` cards, `16 px` outlined `×N` badge (and **`2/3` numeral only** on *Phù Bảo* cards — `● ● ○` + `2/3` in `Selected` side pane only), exact empty-states (`"none"` / `"You carry nothing yet."`), `"Open Workshop"` button, `talisman_pattern` items with `0`-season `Learn Pattern` verb (`🔒` under `Look-only lock`, greyed `"Known"` badge on duplicates), `🔒 Reserved (Sealing)` unsellable badge, `AC-TG-26` capped-offer preview note on pool-capped *Phù Bảo* resale, and exact role badges (never `"used automatically"`). Breakthrough Preview defaults `pha_canh` `ON` on first pill attempt (opt-out allowed, step-lock badge once used, read-only open / mutations locked under `Look-only lock`). Travel Focus Comparison hosts opt-in `OFF` toggles for `an_than` and `suc_dia` (`disabled` on Teleport Arrays) with live time/hazard preview, combined application order note, and amber `⚠` cap-truncation warnings (`> 2.0` seasons / `> 3` stretches). Event Cards host in-context `than_hanh` (flee) and `an_than` (hide) opt-in toggles that remain **enabled** during blocking events.
- [x] **AC-4 (Retained Multi-Resolution Screenshots, Accessibility, M3-Ready String Hygiene, & Frame-Time Verification — `AC-UX-TL-02`, `AC-UX-TL-10`, `AC-UX-TL-11`, `AC-UX-TL-12`, `AC-UX-TL-13`, `AC-TL-19`)**: Retained screenshots at `1280×720` (`UiScale 100%`) and `1920×1080` (`UiScale 150%`) in `production/qa/evidence/talisman-touchpoints-1280x720.png` and `production/qa/evidence/talisman-touchpoints-1920x1080.png` (covering `CombatTab`, Fight Prep Safety Latch, Fight Screen `pb_windup`/Blood-Essence/`Talismans Used`, `InventoryWindow`, and Travel Focus Comparison) verify clean semantic string constants/formatting helpers (zero concatenated fragments, single-language labels per control, ready for mechanical M3 `loc.t()`/`loc.tn()` swap), zero clipped labels under synthetic `+40%` label-length expansion and Vietnamese stacked diacritics (`1.35 <= line_height/px <= 1.55`; deferring `Loc`/`loc.t()`/`[MISSING:...]`/`en_PSEUDO` runtime verification to `m3-localization`), WCAG contrast (`>= 4.5:1` text / `>= 3.0:1` frames/controls, zero dark rarity hexes on rosewood/dark ground, zero brass on parchment), `PlaceholderArt` fallback, Red-Green Colorblind non-color backups (`SAFE`/`ARMED`, element glyphs, rarity words, `⚠`), Reduced Motion `0 ms` transitions (`<= 3 flashes/s`), keyboard/Gamepad (`R3` Inspect mode on Fight Screen) reachability, AccessKit announcements, and `<= 16.7 ms` frame time (`never > 33 ms`).

---

## Implementation Notes

*Derived from `ADR-0005`, `ADR-0006`, & `ADR-0010` Implementation Guidelines:*

1. **`CombatTab` & Formation Board (`src/ui/windows/character_window.gd`, `src/ui/formations/formation_board.gd`):**
   - Keep `C2` Board at full `~52%` width at `1280×720`; add Dedicated Talisman Slots (`free_slots[talisman]`) sub-row under Plain Slots and collapsible Guard & *Phù Bảo* Inspector in `C3` wired to `GameSession` actions (`slot_talisman`, `set_talisman_guard`, `set_phu_bao_blind_auto_arm`).
   - Dim Formation bronze rings to `"empty"` state for unarmed (`SAFE`/`blind_auto_arm == false`) or exhausted talismans.
2. **Fight Prep & Fight Screen (`src/ui/fight/fight_screen.gd`, `src/ui/fight/fight_slot.gd`, `src/ui/fight/fight_chip.gd`, `src/ui/fight/fight_log_view.gd`, `src/ui/windows/tribulation_screen.gd`):**
   - Wire Fight Prep Offense/Defense toggles and *Phù Bảo* Safety Latch (`set_fight_prep_talisman`, `set_phu_bao_safety_latch`, allowed in-context during blocking events).
   - Implement distinct Combat tile visuals (`#BFB39A` chamfered ward + stacked-bar badge for `kim_cuong`, `#B08D57` + diamond mark for `than_hanh`, interior-only monochrome imperial-seal banner + crest for *Phù Bảo*, `11 px` tabular corner badges), `<= 24`-char `"Blind · Prep OFF"` header badge, `STATUS`-row `pb_windup` progress bar, `"-N Blood-Essence"` floating HP indicator, Tribulation `run_pb_charges` / `run_remaining` display, and Post-Fight `Talismans Used` block covering all 8 non-fire reasons.
3. **`InventoryWindow`, Breakthrough Preview, Travel Focus Comparison, & Event Cards (`src/ui/windows/inventory_window.gd`, `src/ui/windows/item_card_view.gd`, `src/ui/windows/focus_comparison.gd`, `src/ui/greybox/map_screen.gd`):**
   - Update `InventoryWindow` Talismans inset cards (`16 px` `×N` / `2/3` numeral only; `● ● ○` + `2/3` in `Selected` pane only), add `"Open Workshop"`, `Learn Pattern`, `🔒 Reserved (Sealing)`, `AC-TG-26` capped-offer preview, and replace `"used automatically"` with exact role badges.
   - Wire `toggle_utility_talisman` on Breakthrough Preview (`pha_canh`, default ON first pill attempt, locked under `Look-only lock`), Travel Focus Comparison (`suc_dia`/`an_than` with amber `⚠` cap-truncation warnings), and Event Cards (`than_hanh`/`an_than`, allowed in-context under `Look-only lock`).
4. **Run-and-Observe Verification (`.agents/docs/run-and-observe.md`):** Capture retained screenshots at `1280×720` and `1920×1080` under `production/qa/evidence/talisman-touchpoints-*.png` and run `ui_frontend_rule_test.gd` + `ui_no_builtin_tooltips_test.gd`.

---

## Out of Scope

*Handled by neighbouring stories or future milestones — do not implement here:*

- **M2 (`m2-guidance-and-dao-do`)**: Ambush/Blind enemy *Phù Bảo*/pouch qualitative caution chip (`W6`) and `#18` Advisor alerts.
- **M2 (`m2-npc-builds`)**: NPC `phu_luc`/`talisman_maker` real-fight talisman pouches (`#24` Phase B4).
- **M3 (`m3-localization`, `m3-audio-integration`)**: Full `.po` translation prose extraction and audio SFX implementation.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/ui/windows/character_window.gd`
- `src/ui/formations/formation_board.gd`
- `src/ui/fight/fight_screen.gd`
- `src/ui/fight/fight_slot.gd`
- `src/ui/fight/fight_chip.gd`
- `src/ui/fight/fight_log_view.gd`
- `src/ui/windows/tribulation_screen.gd`
- `src/ui/windows/inventory_window.gd`
- `src/ui/windows/item_card_view.gd`
- `src/ui/windows/focus_comparison.gd`
- `src/ui/greybox/map_screen.gd`
- `assets/data/ui_hud.json`
- `assets/data/ui_windows.json`
- `tests/unit/ui/ui_talisman_touchpoints_test.gd` (new — unit test suite covering AC-1..AC-4)
- `production/qa/evidence/talisman-touchpoints-1280x720.png` (new — retained 720p CombatTab screenshot)
- `production/qa/evidence/talisman-touchpoints-1920x1080.png` (new — retained 1080p CombatTab screenshot)
- `production/qa/evidence/talisman-touchpoints-fight-1280x720.png` (new — retained 720p Fight Screen screenshot)
- `production/qa/evidence/talisman-touchpoints-fight-1920x1080.png` (new — retained 1080p Fight Screen screenshot)
- `production/qa/evidence/talisman-touchpoints-inventory-1280x720.png` (new — retained 720p Inventory Talismans inset screenshot)
- `production/qa/evidence/talisman-touchpoints-inventory-1920x1080.png` (new — retained 1080p Inventory Talismans inset screenshot)
- `production/qa/evidence/talisman-touchpoints-travel-1280x720.png` (new — retained 720p Travel Focus Comparison screenshot)
- `production/qa/evidence/talisman-touchpoints-travel-1920x1080.png` (new — retained 1080p Travel Focus Comparison screenshot)

---

## QA Test Cases

*Written by `qa-lead` at story creation (`review_mode: full`). Execute via run-and-observe across both resolutions and verify automated UI guard suites.*

- **AC-1**: `CombatTab` `C1–C5` pouch/inspector & Fight Preparation Safety Latch
  - Setup: Open `CharacterWindow -> CombatTab` at `1280×720` with slotted `hoa_cau`, `kim_cuong`, `free_slots[talisman]`, and a T2 *Phù Bảo* (`gap = 2`); then trigger Foreseen, Ambush, and Blind encounters (including while a blocking event is pending).
  - Verify: Measure `C2` Board width; slot/unslot via click/keyboard; assign unguarded/always-true guard to *Phù Bảo* to observe amber `⚠` banner; inspect Blind Auto-Arm helper note; verify Fight Prep initializes Prep `OFF` (`huyen_thuan_phu` disabled with only `Common Ward`) and Safety Latch `SAFE` with `gap >= 1` blood-essence risk disclosure, and stays interactive during blocking event while `CombatTab` locks.
  - Pass condition: `C2` Board stays uncrushed at `1280×720`; all 6 guard presets work; Foreseen/Ambush default `OFF`/`SAFE`; Blind skips Fight Prep; `Look-only lock` partitions `CombatTab` (locked) vs Fight Prep (allowed).

- **AC-2**: Fight Screen tile grammars, `pb_windup`, `"-N Blood-Essence"`, Tribulation `run_pb_charges`, & Post-Fight `Talismans Used`
  - Setup: Run a Foreseen fight with `kim_cuong`, `than_hanh`, and `ARMED` cross-realm *Phù Bảo* at `live_qi = 0`, a Blind fight, an interrupted windup fight, and a 3-wave Heavenly Tribulation.
  - Verify: Inspect Combat tiles (`kim_cuong` `#BFB39A` chamfered ward + stacked-bar badge, `than_hanh` `#B08D57` + diamond mark, interior-only monochrome *Phù Bảo*, `>= 32×32 px`, `11 px` corner numeral, NO `● ● ○` pips), Formation bronze ring dim on unarmed/exhausted, `<= 24`-char `"Blind · Prep OFF"` badge + Log notice, `STATUS`-row `pb_windup` bar, `"-N Blood-Essence"` float, live `run_pb_charges` / `run_remaining`, and Post-Fight `Talismans Used` with all 8 non-fire reasons.
  - Pass condition: All visual grammar rules, blood-essence disclosures, Tribulation wave counters, and 8 non-fire reasons render accurately with `<= 16.7 ms` frame time and `<= 3 flashes/s`.

- **AC-3**: `InventoryWindow`, Breakthrough Preview, Travel Focus Comparison, & Event Cards
  - Setup: Open `InventoryWindow` (empty, Talismans-only empty, populated with stacks, *Phù Bảo*, `talisman_pattern`, duplicate pattern, and `reserved: true` sealing items), Breakthrough Preview (pill vs bare vs under `Look-only lock`), Travel Focus Comparison (`> 2.0` s / `> 3` stretches and Teleport Array), and an active blocking Event Card.
  - Verify: Check `116×132` card `2/3` numeral vs `Selected` pane `● ● ○` + `2/3`, exact empty-state text, `"Open Workshop"` link, `Learn Pattern` & `"Known"` badge, `🔒 Reserved (Sealing)` sell refusal, role badges (zero `"used automatically"`), Breakthrough default-ON opt-out, Travel amber `⚠` cap-truncation warnings & Teleport Array refusal, and Event Card in-context toggles under `Look-only lock`.
  - Pass condition: Every surface obeys its exact §5.7 contract and `Look-only lock` partition with zero `WorldDB` leaks.

- **AC-4**: Retained multi-resolution screenshots, accessibility, M3-ready string hygiene, & static UI rule suites
  - Setup: Capture `production/qa/evidence/talisman-touchpoints-1280x720.png` and `production/qa/evidence/talisman-touchpoints-1920x1080.png`; verify active M1 UI strings plus synthetic `+40%` label-length expansion and Vietnamese stacked-diacritic overflow (`1.35 <= line_height/px <= 1.55`), Reduced Motion, Red-Green Colorblind check, Gamepad `R3` Inspect mode on Fight Screen, and run `ui_frontend_rule_test.gd` + `ui_no_builtin_tooltips_test.gd`.
  - Verify: Audit clean semantic string constants/formatting helpers (zero concatenated fragments, single-language labels per control, ready for mechanical M3 `loc.t()`/`loc.tn()` swap), contrast (`>= 4.5:1` / `>= 3.0:1`), zero clipping, `PlaceholderArt` fallback, AccessKit announcements, and `0` violations on static UI guard tests (`Loc`/`loc.t()`/`[MISSING:...]`/`en_PSEUDO` runtime verification deferred to `m3-localization`).
  - Pass condition: Both retained PNGs pass visual/contrast/truncation inspection and both UI guard suites exit `0`.

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: Retained screenshots `production/qa/evidence/talisman-touchpoints-1280x720.png` and `production/qa/evidence/talisman-touchpoints-1920x1080.png` (captured via run-and-observe across `CombatTab`, Fight Prep/Screen, `InventoryWindow`, and Travel Focus Comparison) plus passing `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd`.

**Status**: [x] Verified (2026-12-01)
- **Retained Dual-Resolution Screenshots (visually inspected via `read_file` — PASS, zero clipping, overlap, or contrast issues)**:
  - `production/qa/evidence/talisman-touchpoints-1280x720.png` & `production/qa/evidence/talisman-touchpoints-1920x1080.png` (`CombatTab` `C1–C5` with `Outside Formation · Dedicated Talisman Slots`, two-row `C3` click-to-assign Combat Talisman & *Phù Bảo* cards, and expanded `Guard & Phù Bảo Inspector`).
  - `production/qa/evidence/talisman-touchpoints-fight-1280x720.png` & `production/qa/evidence/talisman-touchpoints-fight-1920x1080.png` (Fight Screen with `"Blind · Prep OFF"` header badge, `"Wave 2/3 · PB 3/3"`, distinct `kim_cuong`/`than_hanh`/interior-only monochrome *Phù Bảo* tiles with `11 px` tabular corner numerals, Blind opening log notice, `pb_start` channel log, and Post-Fight `Talismans Used`).
  - `production/qa/evidence/talisman-touchpoints-inventory-1280x720.png` & `production/qa/evidence/talisman-touchpoints-inventory-1920x1080.png` (`InventoryWindow` Talismans inset `116×132` cards with `64 px` icons and `16 px` outlined `2/3` / `×2` numerals only, `"Open Workshop"`, `🔒 Reserved (Sealing)`, and `Selected` pane with `● ● ○` + `2/3`, exact role badge, and `AC-TG-26` capped resale preview; zero `"used automatically"`).
  - `production/qa/evidence/talisman-touchpoints-travel-1280x720.png` & `production/qa/evidence/talisman-touchpoints-travel-1920x1080.png` (`FocusComparison` Travel card with bone-on-rosewood `Súc Địa Phù` / `An Thần Phù` opt-in toggles, combined application order preview, and amber `⚠` cap-truncation warnings).
- **Automated GdUnit4 Verification (Godot 4.7.1, 8/8 suites, 85/85 test cases, 0 errors, 0 failures, 0 orphans, exit `0`)**:
  - `tests/unit/ui/ui_talisman_touchpoints_test.gd`: **8/8 PASS**
  - `tests/integration/ui/ui_frontend_rule_test.gd` (`ADR-0006`): **2/2 PASS**
  - `tests/integration/ui/ui_no_builtin_tooltips_test.gd` (`ADR-0005`): **1/1 PASS**
  - `tests/unit/ui/ui_refining_window_test.gd`: **7/7 PASS**
  - `tests/unit/crafting/talisman_query_and_actions_test.gd`: **4/4 PASS**
  - `tests/unit/ui/ui_character_window_test.gd`: **37/37 PASS**
  - `tests/unit/ui/ui_inventory_window_test.gd`: **19/19 PASS**
  - `tests/unit/ui/ui_focus_comparison_test.gd`: **7/7 PASS**

---

## Dependencies

- Depends on: `production/epics/m1-talismans/story-007-talisman-screen-workshop-ui.md`
- Unlocks: None
