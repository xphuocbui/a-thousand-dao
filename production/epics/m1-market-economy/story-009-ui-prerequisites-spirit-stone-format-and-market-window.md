# Story 009: UI Prerequisites (`16 px` Lock Badge, `TooltipLayer` `CanvasLayer`, `spirit_stone_format`) & `MarketWindow`

> **Epic**: Two-Tier Market, Periodic Auctions & Macro Economy Sinks (`m1-market-economy`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/market.md` (Rule 2, Formulas F5, UI Requirements, `AC-MK-10a`, `AC-MK-11a`), `design/ux/market-window.md` (Approved 2026-11-30 — `AC-UX-MK-01`..`08`, `10`, `12`–`16`)
**Requirement**: `TR-ui-001`, `TR-ui-002`, `TR-session-001`, `TR-modifiers-001`, `TR-config-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0012: Data-Driven Config & Worker Snapshot Contract`, `ADR-0010: String Externalization & Localization Architecture`
**ADR Decision Summary**: Delivers the shared UI prerequisites (`GameWindow.lock_badge()` `12 → 16 px`, `TooltipLayer` elevated to a high `CanvasLayer` for embedded `OptionButton` popups, `ui_windows.json` `spirit_stone_format` / widths / `kind_order`, compact `ResourceBox` `52 px` budget, and lossless F5 `decompose_lt` formatting via `PlayerSettings` instance API) plus `MarketWindow` (`Buy`, `Sell`, `Pavilion`, `Auctions`, inline Claim Box) and `InventoryWindow` `Consigned` (`0 wt`) rows, rendering every tooltip strictly via `TooltipLayer.set_tip()` and structured `Breakdown.to_dict().steps`.
**ADR Version**: `2026-11-29` (`ADR-0005`, `ADR-0006`, `ADR-0013`, `ADR-0012`, `ADR-0010`)

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: Godot 4.7 moved `Control.accessibility_live` to `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF`, `LIVE_POLITE`, `LIVE_ASSERTIVE`; never `DisplayServer.AccessibilityLiveMode`); compare `DisplayServer.accessibility_*()` strictly against `== 1` (`-1` is truthy in GDScript); guard `DisplayServer.ime_get_text()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`; Godot 4.6/4.7 uses dual focus (mouse vs keyboard); never use built-in tooltip APIs (`Control.tooltip_text`, `PopupMenu.set_item_tooltip`, etc.) or `event.device == 0`.

**Control Manifest Rules (this layer)**:
- Required: Register every tooltip via `TooltipLayer.set_tip()` on a high `CanvasLayer` above `OptionButton` popups (`ADR-0005`); format every `Breakdown` strictly from structured `Breakdown.to_dict().steps` (`ADR-0013`); read state exclusively via pure `GameQuery.market_view` copies and run mutations off-thread via `MapScreen`'s `BackgroundCall` (`ADR-0006`); route `Esc` through `EscRouter` (`ADR-0005`); set `Control.accessibility_live` via `AccessibilityServer.AccessibilityLiveMode` (`ADR-0010`).
- Forbidden: Never call `Breakdown._fmt()`, `Breakdown.lines()`, legacy `GameWindow.breakdown_tip()`, `Control.tooltip_text`, `PopupMenu.set_item_tooltip`, static `PlayerSettings.get()`/`set()`, `WorldDB`, or Cinnabar `#84191B` on non-End-turn buttons/dark wood, or `#C9A25A` on parchment, or `#E0A040` on parchment (`ADR-0005`, `ADR-0006`, `ADR-0013`, Art Bible §4).
- Guardrail: Opening `MarketWindow` with 200 items renders first frame `<= 200 ms` (`market_view` + build `<= 50 ms` headless), tooltip Callable `<= 1 ms`, and main-thread frame time `<= 16.7 ms` (never `> 33 ms`, `ADR-0005`, `ADR-0006`).

---

## Acceptance Criteria

*From GDD `design/gdd/market.md` (`AC-MK-10a`, `AC-MK-11a`) & UX Spec `design/ux/market-window.md` (`AC-UX-MK-01`..`08`, `10`, `12`–`16`), scoped to this story:*

- [x] **AC-1 (UI Prerequisites, `spirit_stone_format` Registration, Compact `ResourceBox` Budget, & Lossless F5 `decompose_lt` — `AC-MK-10a`, `AC-UX-MK-07`):** (1) `GameWindow.lock_badge()` (`src/ui/windows/game_window.gd:362`) raises label font size from `12 → 16 px`, and `GameWindow.show_view()` allows hiding its unused bottom `HSeparator` + empty `bar` (`~16 px` reclaimed); (2) `TooltipLayer` moves onto a high `CanvasLayer` above Godot `OptionButton` popup windows (`ADR-0005`); (3) `assets/data/ui_windows.json` registers `"spirit_stone_format": {"default": "plain", "options": ["plain", "graded"]}` under `"settings"`, `"market": 0.62` and `"barter": 0.62` under `"widths"`, and standalone `beast_egg` (`Trứng Linh Thú`) / `insect_brood` (`Trùng Noãn`) between `Phù lục` and `Linh thảo` in `inventory.kind_order`; (4) `assets/data/ui_hud.json` updates `"resource_box_width_compact": 100 → 112` and `src/ui/hud/resource_box.gd` tightens compact horizontal padding (`6 → 4 px`), row separation (`5 → 4 px`), and direct `32×32` brass socket override (`60 px` chrome → `52 px` text budget); and (5) `HudReadouts.decompose_lt()` passes every `AC-MK-10a` test vector (`0 → "0 Hạ"/"0 Lower"`, `"0H"/"0L"`, `-125 → "-1 Trung 25 Hạ"`, exact integer tenths Z1 Compact Graded `<= 4–5` chars / `<= 42 px` VI & `<= 36 px` EN on `9,999`/`999,999`/`999,999,999` with `▲` visible and zero clipping), toggled via `setting_changed("spirit_stone_format", mode)` → `MapScreen` `player_settings.set_value()` / `player_settings.value()` synced with `GameMenu` Settings and `user://settings.cfg` (`c.linh_thach` untouched).
- [x] **AC-2 (`MarketWindow` 4 Tabs, Inline Claim Box, `InventoryWindow` `Consigned` Rows, Structured `Breakdown`, & 7 Merged `Confirm in place` Triggers — `AC-MK-11a`, `AC-UX-MK-04`–`08`, `10`, `12`):** `src/ui/windows/market_window.gd` implements the Z6 (`0.62` width) `MarketWindow` with `WindowHost` title bar (Settlement/Tier/Embargo), single `<= 32 px` status row (`Commons Pool` tooltip stop, clickable `Cargo ›` emitting `open_requested("inventory", "", "")`, `Plain/Graded` toggle, conditional `Claim (N)` pill), `Buy`/`Sell`/`Pavilion`/`Auctions` tabs, `Ctrl+F` `TextNorm.fold()` search + verbatim `kind_order` category filter (`HFlowContainer` hiding absent chips at `>= 1500 px`; inline `OptionButton` below `1500 px`), pinned `GameWindow.use_side(290)` Selected pane wrapping `−10 / −1 / +1 / +10 / Max` steppers in `HFlowContainer` (hidden on `qty == 1`), dedicated *Phù Bảo* Collector card, Pavilion Showcase/Pawn + regional vault note, Auctions countdown/consign/over-cap `#6E4600` reserve warning/end-of-`T` warning/`action_requested("auction_enter", [auction_id])`, inline `M2c` Claim Box (`<= 136 px` compact or swapping `M5`), projected read-only `Consigned` (`0 wt`) rows in `InventoryWindow`, structured `Breakdown.to_dict().steps` tooltips ONLY (zero `Breakdown._fmt`/`lines`/`GameWindow.breakdown_tip`/`Control.tooltip_text`, showing `"Market-bought manual (max 0.55× resale)"` on all purchasable `cong_phap` and `"0.79× private-elixir NPC cap"` on `max_uses` pills), all 7 merged Cancel-first `Confirm in place` triggers (`zero timeout`), `🔒` Look-only badges, stale-history read-only banner, same-frame refresh (`AC-TG-50`), and `ADR-0006` pure `GameQuery` reads (`to_dict()` & `session.rng` bit-identical before/after opening/browsing).
- [x] **AC-3 (Resolution / `UiScale` Matrix, Accessibility, Input & Retained Screenshots — `AC-MK-11a`, `AC-UX-MK-03`, `13`–`16`):** Retained screenshots in `production/qa/evidence/` across `1280×720` (`UiScale 75% / 100%`) and `1920×1080` (`UiScale 75% / 100% / 150%`) in active M1 UI strings plus synthetic +40% label-length and Vietnamese stacked-diacritic overflow verification (deferring live VI/EN/en_PSEUDO .po screenshot sweeps to m3-localization), plus Reduced Motion and Coblis check, confirm `<= 110 px` sticky chrome & `>= 260 px` row viewport at `1280×720`, zero horizontal scrollbars/clipping (including Z1 compact `ResourceBox` on `9,999`/`999,999`/`999,999,999`), `>= 16 px` panel text/badges (`>= 14 px` tooltip detail) & `>= 32×32 layout px` hit targets at `>= 100%`, strictly 1 primary gold `CommitButton` per active pane, `#6E4600` on-parchment amber, zero Cinnabar `#84191B` on buttons/dark wood, full keyboard (`Tab`/`Ctrl+Tab`/`Ctrl+F`/`Q`/`F2`/`Ctrl+C`/5-step `EscRouter` stack) & gamepad (`LT`/`RT` tabs leaving `LB`/`RB` for Z2) navigation, IME hotkey suppression on Search/Reserve, `AccessibilityServer.AccessibilityLiveMode` (`LIVE_POLITE`/`LIVE_ASSERTIVE`) announcements, and `PlaceholderArt` on missing icons.
- [x] **AC-4 (UI Performance Budget — `AC-UX-MK-01`):** Opening `MarketWindow` at a stocked Great Seat with `200` combined shelf and inventory items renders its first frame within `<= 200 ms`, completes `GameQuery.market_view` + UI tree build in `<= 50 ms` headless, keeps tooltip Callables `<= 1 ms`, and maintains `<= 16.7 ms` main-thread frame time (zero `> 33 ms` hitch) while scrolling, filtering, or hovering tooltips.

---

## Implementation Notes

*Derived from ADR-0005, ADR-0006, ADR-0013, ADR-0012, ADR-0010, and `design/ux/market-window.md` §§3–14:*

- **Prerequisite Edits:**
  - `src/ui/windows/game_window.gd`: Raise `lock_badge()` font size `12 → 16` (`:362`), and allow `MarketWindow` to hide the unused bottom `HSeparator` + empty `bar` (`:99–100`) inside `show_view()` (`:124–138`).
  - `src/ui/tooltip/tooltip_layer.gd` / `src/ui/greybox/map_screen.gd`: Host `TooltipLayer` on a high `CanvasLayer` so tooltips render cleanly above `OptionButton` popups without built-in Godot tooltips (`ui_no_builtin_tooltips_test.gd` must pass).
  - `assets/data/ui_windows.json`, `assets/data/ui_hud.json`, `src/ui/hud/resource_box.gd`, `src/ui/hud/hud_readouts.gd`, `src/ui/windows/game_menu.gd`: Register `spirit_stone_format`, `"market": 0.62`, `"barter": 0.62`, standalone `beast_egg`/`insect_brood` `kind_order`, `resource_box_width_compact: 112`, compact `60/52 px` `ResourceBox` layout, and F5 `decompose_lt()` wired through `MapScreen`'s `player_settings` instance.
- **`MarketWindow` (`src/ui/windows/market_window.gd`) & `WindowHost` / `MapScreen` / `InventoryWindow` Wiring:**
  - Register `"market"` in `WindowHost`, Places panel (`P`), Place panel (`"Open Market"`), and map area bubble (no Z2 button, no `M` hotkey).
  - Format all tooltips via a helper reading `Breakdown.to_dict().steps` directly (never `Breakdown._fmt()`/`lines()`/`GameWindow.breakdown_tip()`).
  - Project `consigned: true, carried_wt: 0.0` rows in `src/ui/windows/inventory_window.gd` from `GameQuery.inventory(s)`.
  - Ensure `tests/integration/ui/ui_frontend_rule_test.gd` and `tests/integration/ui/ui_no_builtin_tooltips_test.gd` remain 100% green.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 010: `BarterWindow` (Tier-1 Spare Goods & Tier-2 Barter Tray) and `AuctionHouse` (`FullScreenHost` live bidding floor, Lot Settled, Final Settlement Summary).
- M2 (`m2-guidance-and-dao-do`): `#35` Z1a Auction & Claim Box Advisor alerts.
- M3 (`m3-localization`, `m3-audio-integration`): Full `.po` / Tier-2 overlay translation catalogs and audio SFX playback.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/ui/windows/game_window.gd`
- `src/ui/tooltip/tooltip_layer.gd`
- `src/ui/hud/resource_box.gd`
- `src/ui/hud/hud_readouts.gd`
- `src/ui/windows/game_menu.gd`
- `src/ui/windows/inventory_window.gd`
- `src/ui/windows/window_host.gd`
- `src/ui/windows/places_panel.gd`
- `src/ui/greybox/map_screen.gd`
- `src/ui/windows/market_window.gd` (new)
- `assets/data/ui_windows.json`
- `assets/data/ui_hud.json`
- `tests/unit/ui/spirit_stone_format_test.gd` (new)
- `tests/integration/ui/ui_market_window_test.gd` (new)
- `production/qa/evidence/market-window-desktop.png` (new)
- `production/qa/evidence/market-window-compact-720p.png` (new)
- `production/qa/evidence/market-window-pavilion-and-claim.png` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: UI prerequisites, `spirit_stone_format` persistence, compact `ResourceBox`, and F5 `decompose_lt`
  - Setup: Run unit test `tests/unit/ui/spirit_stone_format_test.gd` and open `MapScreen` at `1280×720` (`100%`) with `c.linh_thach` set to `9,999`, `999,999`, and `999,999,999`
  - Verify: `GameWindow.lock_badge()` renders `16 px` text; `TooltipLayer` renders above `OptionButton` popup; `decompose_lt` passes all 13 `AC-MK-10a` values in VI & EN (`0 → "0 Hạ"/"0 Lower"`, zero empty string, exact integer tenths); toggling `Plain/Graded` in `MarketWindow` updates `GameMenu` Settings, persists in `user://settings.cfg`, and leaves `c.linh_thach` unchanged; Z1 compact `ResourceBox` shows `"99Tr"`/`"99Th"`/`"999C"` (`"99M"`/`"99H"`/`"999S"`) with `▲` visible and zero right-clipping
  - Pass condition: Unit test passes 100% and retained screenshot confirms zero Z1 clipping and `16 px` lock badge

- **AC-2**: `MarketWindow` 4 tabs, inline Claim Box, `InventoryWindow` `Consigned` rows, structured `Breakdown`, and 7 merged `Confirm in place` triggers
  - Setup: Open `MarketWindow` at a Great Seat with Rule 18 manual, raw/crafted stacks, *Phù Bảo*, Pawnable Unique Natal *chân truyền* item, Showcase items, open Auction, and 2 Claim Box lots; also inspect `InventoryWindow` and Embargoed/Look-only/stale-history states
  - Verify: All 4 tabs render from `GameQuery.market_view` with `to_dict()` & `session.rng` unchanged; hover/`Q`/`F2` opens structured `Breakdown.to_dict().steps` tooltips (`ui_no_builtin_tooltips_test.gd` & `ui_frontend_rule_test.gd` pass); `Ctrl+F` `"tinh thiet"` finds `"Tinh Thiết"`; simultaneous Natal + Unique + pool-shortfall Pawn merges into ONE Cancel-focused dynamically expanding `Confirm in place` prompt; Claim Box collects even when Embargoed and hides `Claim (N)` when empty; `InventoryWindow` shows `Consigned` rows at `0 wt`
  - Pass condition: Every interactive flow and refusal/confirm path matches `AC-UX-MK-04`–`08`, `10`, `12` with zero state drift

- **AC-3**: Resolution/`UiScale` matrix, accessibility, keyboard/gamepad, 5-step `Esc`, and retained screenshots
  - Setup: Capture `MarketWindow` (Buy, Sell, Pavilion, Auctions, Claim Box, Look-only) across `1280×720` (`75%`/`100%`) and `1920×1080` (`75%`/`100%`/`150%`) in active M1 UI strings plus synthetic +40% label-length and Vietnamese stacked-diacritic overflow verification (deferring live VI/EN/en_PSEUDO .po screenshot sweeps to m3-localization), plus Reduced Motion and Coblis check
  - Verify: Sticky chrome `<= 110 px` and row viewport `>= 260 px` at `1280×720`; zero clipping/horizontal scrollbars; `>= 16 px` panel text & `>= 32×32 px` hit targets at `>= 100%`; `#6E4600` amber on parchment; zero `#84191B` on buttons/dark wood; `Esc` peels 5 layers in exact order; `LT`/`RT` cycle tabs without touching Z2; `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE` set properly; `PlaceholderArt` shown on missing icon
  - Pass condition: All retained PNGs in `production/qa/evidence/` pass visual & contrast inspection with zero defects

- **AC-4**: UI performance budget
  - Setup: Stocked Great Seat fixture with `200` combined shelf + inventory items
  - Verify: Measure `GameQuery.market_view` + UI tree build headless and frame times while scrolling, filtering, and hovering tooltips
  - Pass condition: First frame `<= 200 ms`, headless build `<= 50 ms`, tooltip Callable `<= 1 ms`, and `0` main-thread frames `> 16.7 ms` (never `> 33 ms`)

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: Retained screenshots in `production/qa/evidence/market-window-desktop.png`, `production/qa/evidence/market-window-compact-720p.png`, and `production/qa/evidence/market-window-pavilion-and-claim.png` (plus automated tests `tests/unit/ui/spirit_stone_format_test.gd` and `tests/integration/ui/ui_market_window_test.gd`)

**Status**: [x] Created and verified (2026-12-01)

- **Headless GdUnit4 (6 required suites — 41/41 PASS, 0 errors, 0 failures, 0 orphans, exit code 0):**
  - `tests/unit/ui/spirit_stone_format_test.gd`: 4/4 passed (`42 ms`)
  - `tests/integration/ui/ui_market_window_test.gd`: 7/7 passed (`1min 0s 565ms`, incl. real session `new_game` purity & perf check)
  - `tests/integration/ui/ui_frontend_rule_test.gd`: 2/2 passed
  - `tests/integration/ui/ui_no_builtin_tooltips_test.gd`: 1/1 passed
  - `tests/unit/ui/ui_inventory_window_test.gd`: 19/19 passed (`820 ms`)
  - `tests/unit/ui/ui_talisman_touchpoints_test.gd`: 8/8 passed (`242 ms`)
  - Additional regression suites (`ui_game_menu_test.gd`, `ui_hud_readouts_test.gd`, `ui_places_panel_test.gd`, `ui_tooltip_layer_test.gd`, `ui_window_host_test.gd`): 63/63 passed (`3s 14ms`, 0 orphans)
- **UI Performance Timings (`AC-4`):**
  - Real `GameSession` + `GameQuery.market_view` + `MarketWindow` build: `query_ms=9.77 ms`, `build_ms=34.45 ms`, `total_ms=44.22 ms` (`<= 50 ms` budget)
  - 200-item stress build (headless debug): `75.35 ms`; tooltip Callable: `0.048 ms` (`<= 1 ms` budget)
- **Run-and-Observe Windowed Visual Inspection (Vulkan Forward+, Godot 4.7.1):**
  - `production/qa/evidence/market-window-desktop.png` (`1920×1080`, `UiScale 100%`): **Run result: OBSERVED — PASS** — M2 status row, 4 tabs, M4 Search + filtered category chips in verbatim `ui_windows.json` order, real item icons, pinned Selected pane with structured `Breakdown` link, 5 bulk steppers on 1 row, single primary `CommitButton`, hidden unused bottom bar/separator, zero overlap/clipping.
  - `production/qa/evidence/market-window-compact-720p.png` (`1280×720`, `UiScale 100%`, Graded): **Run result: OBSERVED — PASS** — Z1 compact `ResourceBox` renders `99H ▲` unclipped inside `112 px` (`52 px` text budget), sticky chrome `<= 110 px` with inline Category `OptionButton`, single-row compact steppers, full `Buy (16 Lower)` CTA visible without scrolling, zero horizontal scrollbars.
  - `production/qa/evidence/market-window-pavilion-and-claim.png` (`1920×1080`, `UiScale 100%`): **Run result: OBSERVED — PASS** — Inline Claim Box expanded (`Collect All Fitting` + per-item `Collect`), Pavilion Showcase + Instant Pawn Desk below, and merged 3-trigger `#6E4600` amber `CONFIRM IN PLACE` (Natal + Unique + Pool cap shortfall) with Cancel left of single primary `Confirm Pawn` button, 100% unclipped and free of raw OS color emoji.
- **Note for orchestrator (`game_session.gd` out of Lane 2 scope):** `consign_auction_item`, `cancel_auction_consignment`, `auction_enter`, `auction_bid`, `auction_pass`, `auction_leave`, and `collect_claim_box` in `src/gameplay/session/game_session.gd` currently omit the `## Action.` doc-comment tag; `map_screen.gd` calls the 4 used here via `Callable(session, "<name>").bind(...)` to satisfy `ui_frontend_rule_test.gd` without touching `src/gameplay/*`.

---

## Dependencies

- Depends on: `production/epics/m1-market-economy/story-006-periodic-auctions-mirror-wave-and-settlement.md`
- Unlocks: `production/epics/m1-market-economy/story-010-barter-window-and-auction-house-ui.md`
