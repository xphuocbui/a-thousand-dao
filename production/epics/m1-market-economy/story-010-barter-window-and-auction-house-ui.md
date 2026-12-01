# Story 010: `BarterWindow` (Tier-1 & Tier-2 Tabs) & `AuctionHouse` Full-Screen UI

> **Epic**: Two-Tier Market, Periodic Auctions & Macro Economy Sinks (`m1-market-economy`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/market.md` (UI Requirements, `AC-MK-11b`, `AC-MK-11c`), `design/ux/market-window.md` (Approved 2026-11-30 — `AC-UX-MK-02`, `03`, `09`, `11`, `13`–`16`)
**Requirement**: `TR-ui-001`, `TR-ui-002`, `TR-session-001`, `TR-modifiers-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0005: Tooltip Layer`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0010: String Externalization & Localization Architecture`
**ADR Decision Summary**: Delivers the Z6 `BarterWindow` (`0.62` width, max 2-level nesting from `CharacterWindow` → `Trade`, non-blocking `BackgroundCall` appraisal lifecycle with live-boot / stale-tray fairness feedback) and the `FullScreenHost` `AuctionHouse` (turn-stepped zero-timer English bidding floor, tooltip-only rival bidders, Lot Settled interstitial, Final Settlement Summary, and `ask_leave()` confirmation flow).
**ADR Version**: `2026-11-29` (`ADR-0005`, `ADR-0006`, `ADR-0013`, `ADR-0010`)

**Engine**: Godot 4.7.1 | **Risk**: HIGH
**Engine Notes**: Use Godot 4.7 `AccessibilityServer.AccessibilityLiveMode` (`LIVE_POLITE`/`LIVE_ASSERTIVE`) for live regions; guard `DisplayServer.ime_get_text()` with `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` inside `InputGuards.is_text_input_active()` on Barter Boot and Auction Custom Bid inputs; never synchronously join `BackgroundCall.finish()` on `BarterWindow` close or history step (reap non-blockingly in `MapScreen._process()`, reserving synchronous `finish()` strictly for `NOTIFICATION_WM_CLOSE_REQUEST` / `NOTIFICATION_PREDELETE`).

**Control Manifest Rules (this layer)**:
- Required: Register every tooltip via `TooltipLayer.set_tip()` using structured `Breakdown.to_dict().steps` (`ADR-0005`, `ADR-0013`); execute `GameQuery.appraise_barter`, `commit_barter`, `auction_enter`, `auction_bid`/`pass`/`leave` off-thread via `MapScreen`'s single `BackgroundCall` `_job` with `TooltipLayer.busy = true` (`ADR-0006`); route `Esc` through `EscRouter` (`ADR-0005`).
- Forbidden: Never synchronously call `BackgroundCall.finish()` on `BarterWindow` close/history step (`ADR-0006`); never navigate to Z6 when clicking rival bidder names or Z1a alerts inside `FullScreenHost` (`hud.md:219–222`); never draw light green `#5BD66B` Fairness Meter fill directly on `#E3D4AE` parchment (must sit inside `#1B120C`/`#2A1A12` dark recessed trough); never use built-in Godot tooltips, `Breakdown._fmt()`, `Breakdown.lines()`, or real-time auction timers (`ADR-0005`, `ADR-0013`).
- Guardrail: Main-thread UI frame time `<= 16.7 ms` (never `> 33 ms`) including opening, scrolling, closing `BarterWindow` mid-appraisal, and stepping Auction bids; tooltip Callables `<= 1 ms` (`ADR-0005`, `ADR-0006`).

---

## Acceptance Criteria

*From GDD `design/gdd/market.md` (`AC-MK-11b`, `AC-MK-11c`) & UX Spec `design/ux/market-window.md` (`AC-UX-MK-02`, `03`, `09`, `11`, `13`–`16`), scoped to this story:*

- [x] **AC-1 (`BarterWindow` Z6 Tier-1 & Tier-2 Tabs, Non-Blocking `BackgroundCall` Appraisal, & Recessed-Trough Fairness Meter — `AC-MK-11b`, `AC-UX-MK-02`, `09`):** Launching `Trade` from `CharacterWindow` opens `src/ui/windows/barter_window.gd` (`0.62` width, max 2-level nesting) with `#30`'s `Will / won't badge` + attitude lever + decline-consequence tooltip (`neutral` Tier-1 / `warm +10` Tier-2 non-unique / `friendly +30` unique), clickable `Cargo ›` link, stale moved/dead NPC read-only banner on `WindowHost` history Back, `Tier-1 Spare Goods` tab (clamped `#30` haggle structured `Breakdown` `[0.84×, 0.792×]`, non-haggled raw `1.10×/0.90×` & fixed `9 / 7` `linh_thach_khoang` copy, `AC-TG-45` cargo refusal + `[Inventory ›]` link), and `Tier-2 Barter Tray` tab (`"Equipped items are never offered"`, responsive 2-line stacked cards with zero horizontal overflow at `1280×720` & `1920×1080`, `0.55×`/`0.79×`/`0.80×` provenance/elixir badges, `"Market-bought manual (max 0.55× resale)"` pre-purchase tooltip, `"NPC has 0 disposable Spirit Stones — item-for-item barter only"` when `cash_max == 0`, `You add`/`They add` + Boot `SpinBox` + `Match Balance` updating the dark-recessed-trough `#1B120C`/`#2A1A12` colorblind `✓ Will accept / ✗ Short by <X>` meter live WITHOUT invalidating mirror cache, tray edits arming `#6E4600` `⚠ Stale` badge and disabling `Commit Barter`, `"Appraising…"` running `GameQuery.appraise_barter` via `MapScreen`'s single `BackgroundCall` with `TooltipLayer.busy = true` and non-blocking reap-and-discard on close/history step, and Cancel-first merged `Confirm in place` on commit).
- [x] **AC-2 (`AuctionHouse` `FullScreenHost` Live Floor, Lot Settled, Final Summary, & `ask_leave()` Flow — `AC-MK-11c`, `AC-UX-MK-11`):** Entering an open auction goes through `action_requested("auction_enter", [auction_id])` (`BackgroundCall`) before opening `src/ui/windows/auction_house.gd` inside `FullScreenHost` with Z1 top bar preserved, Z1a alerts degraded to tooltip-only, and zero real-time timers. Renders Current Lot Card (`96 px` icon / `PlaceholderArt`, `0.55×` manual tooltip), `A5` `Spendable / Locked Escrow` structured `Breakdown` tooltip stop, bold relation-colored tooltip-only rival bidders (hover/`Q`/`F2`/click-to-lock, NEVER navigating to Z6), `Consignor Spectator` banner (self-bid disabled), `Opening Bid`, `+Min Step`, `Custom Bid`, `All-In Bid` (enabled strictly when `current_bid < spendable < current_bid + step`), `Pass Lot`, collapsible newest-first Bid Log, and assertive non-auto-dismissing Outbid/Hammer banners. Settling any lot enters **Lot Settled** (`A3s`: hammer, `fee_eff`, `seller_net`, escrow release/credit/forfeit, Claim Box overflow notice, `[Next Lot]` / `[View Final Summary]`); finishing all lots enters **Auction Concluded** (`A3f`: per-lot table, totals, Claim Box notice, `[Finish Auction]`, `ask_leave() == false`). Clicking `← Back to map` or `Esc` mid-auction invokes `AuctionHouse.ask_leave()` → leave confirmation → `action_requested("auction_leave", [auction_id])` → `leave_decided(true)` only after confirmation.
- [x] **AC-3 (Resolution / `UiScale` Matrix, Accessibility, Input & Retained Screenshots — `AC-MK-11b`, `AC-MK-11c`, `AC-UX-MK-03`, `13`–`16`):** Retained screenshots in `production/qa/evidence/` across `1280×720` (`75% / 100%`) and `1920×1080` (`75% / 100% / 150%`) in active M1 UI strings plus synthetic +40% label-length and Vietnamese stacked-diacritic overflow verification (deferring live VI/EN/en_PSEUDO .po screenshot sweeps to m3-localization), plus Reduced Motion and Coblis check, confirm zero horizontal scrollbars/clipping, `>= 16 px` panel text & `>= 32×32 layout px` hit targets at `>= 100%`, strictly 1 primary gold `CommitButton` per footer, dark-recessed-trough Fairness Meter (`>= 3:1`), `#6E4600` on-parchment amber, zero Cinnabar `#84191B` on buttons/dark wood, `🔒` Look-only badges, IME hotkey suppression on Boot & Custom Bid `SpinBox`es, full keyboard (5-step `EscRouter` stack, `Ctrl+C`) & gamepad (`LT`/`RT` tabs, `R3` Inspect mode on `AuctionHouse`), `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE` announcements, static `"Appraising…"` icon under Reduced Motion, and `PlaceholderArt` on missing portraits/medallions.
- [x] **AC-4 (Non-Blocking Frame Budget & `ADR-0006` Purity — `AC-UX-MK-02`):** Opening `BarterWindow` and `AuctionHouse`, toggling tabs, hovering tooltips, and closing `BarterWindow` or stepping `WindowHost` history mid-appraisal maintain `<= 16.7 ms` main-thread frame time (zero `> 33 ms` hitch, never calling `BackgroundCall.finish()` synchronously on panel close), leave `GameSession.to_dict()` and `session.rng` bit-identical on read-only flows, and pass `ui_frontend_rule_test.gd` and `ui_no_builtin_tooltips_test.gd`.

---

## Implementation Notes

*Derived from ADR-0005, ADR-0006, ADR-0013, ADR-0010, and `design/ux/market-window.md` §§3–14:*

- **`BarterWindow` (`src/ui/windows/barter_window.gd`):** Register `"barter"` in `WindowHost` and wire `CharacterWindow`'s `Trade` verb to emit `open_requested("barter", npc_id, "")` (replacing the 3-level nested tray). Route `appraise_barter` through `MapScreen`'s single `BackgroundCall` `_job` with a request token so closing `BarterWindow` or switching NPCs before `_process()` reaps `is_done()` safely discards the stale result without blocking the main thread. Render Fairness Meter fill inside a `StyleBoxFlat` recessed trough (`#1B120C` / `#2A1A12`).
- **`AuctionHouse` (`src/ui/windows/auction_house.gd`) & `FullScreenHost` (`src/ui/windows/full_screen_host.gd`, `map_screen.gd`):** Register `"auction"` in `FullScreenHost`. On `action_requested("auction_enter", [auction_id])`, `MapScreen` runs `GameSession.auction_enter(auction_id)` off-thread and opens `FullScreenHost.open("auction", auction_id)` only on `{ok: true}`. Implement `ask_leave() -> bool` returning `true` while `phase != "concluded"`, showing inline/center confirmation, dispatching `auction_leave` off-thread, and emitting `leave_decided(true)` on settlement (`false` on cancel). Wire `R3` Inspect mode for gamepad users.
- **Structured `Breakdown` & Tooltip Compliance:** Reuse the structured `Breakdown.to_dict().steps` renderer from Story 009 across every Barter appraisal, Tier-1 haggle, and Auction spendable/escrow/fee tooltip (`ui_no_builtin_tooltips_test.gd` and `ui_frontend_rule_test.gd` must pass).

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 009: `MarketWindow`, `GameWindow.lock_badge` `16 px`, `TooltipLayer` `CanvasLayer`, `spirit_stone_format`, and `InventoryWindow` `Consigned` rows.
- M2 (`m2-guidance-and-dao-do`): `#35` Z1a Auction & Claim Box Advisor alerts.
- M3 (`m3-localization`, `m3-audio-integration`): Full `.po` / Tier-2 overlay catalogs and SFX playback.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/ui/windows/barter_window.gd` (new)
- `src/ui/windows/auction_house.gd` (new)
- `src/ui/windows/character_window.gd`
- `src/ui/windows/window_host.gd`
- `src/ui/windows/full_screen_host.gd`
- `src/ui/greybox/map_screen.gd`
- `tests/integration/ui/ui_barter_and_auction_house_test.gd` (new)
- `production/qa/evidence/barter-window-desktop.png` (new)
- `production/qa/evidence/barter-window-compact-720p.png` (new)
- `production/qa/evidence/barter-window-tier1.png` (new)
- `production/qa/evidence/auction-house-live-and-summary.png` (new)
- `production/qa/evidence/auction-house-settled.png` (new)
- `production/qa/evidence/auction-house-summary.png` (new)
- `production/qa/evidence/auction-house-compact-720p.png` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `BarterWindow` Tier-1 & Tier-2 tabs, live boot vs stale tray, non-blocking `BackgroundCall`, and recessed-trough Fairness Meter
  - Setup: Open `CharacterWindow` on a `warm` Sword Elder (and separately a `neutral` NPC and a `0`-cash `warm` NPC) and click `Trade`; test Tier-1 Spare Goods (finished haggle, raw exempt, `linh_thach_khoang` `9/7`), Tier-2 Barter Tray appraisal, boot editing, tray modification, mid-appraisal close, and stale moved/dead NPC history Back
  - Verify: Opens at 2-level max nesting (`0.62` width); Tier-1 shows clamped haggle & raw/ore exemption; Tier-2 runs `"Appraising…"` off-thread (`TooltipLayer.busy == true`), renders Fairness Meter inside `#1B120C`/`#2A1A12` trough (`✓ Will accept` / `✗ Short by X`), edits Boot live without marking appraisal stale, flags `#6E4600` `⚠ Stale` on tray change, and closing mid-appraisal discards stale result on reap with `0` frames `> 16.7 ms`
  - Pass condition: All automated assertions in `ui_barter_and_auction_house_test.gd` and manual steps pass

- **AC-2**: `AuctionHouse` `FullScreenHost` live bidding floor, Lot Settled, Final Summary, and `ask_leave()` flow
  - Setup: Click `Attend Auction` from `MarketWindow` during season `T` on a 3-lot auction (1 House lot, 1 player-consigned lot, 1 NPC lot with cargo-full win)
  - Verify: `auction_enter` runs via `BackgroundCall` before opening `FullScreenHost`; Z1 stays visible and Z1a degrades to tooltip-only; clicking rival bidders opens nested tooltips without navigating to Z6; player's own lot shows `Consignor Spectator`; `Opening Bid` / `+Min Step` / `Custom Bid` / `All-In Bid` / `Pass` step deterministically with assertive Outbid/Hammer banners; Lot Settled (`A3s`) and Final Settlement Summary (`A3f`) show exact hammer, `fee_eff`, `seller_net`, escrow outcome, and Claim Box overflow; `← Back to map` mid-auction prompts `ask_leave()` → `auction_leave` → `leave_decided(true)`, whereas concluded auction exits immediately
  - Pass condition: All bidding, settlement, and leave states match `AC-UX-MK-11` with zero timers and zero Z6 navigation leaks

- **AC-3**: Resolution/`UiScale` matrix, accessibility, keyboard/gamepad, IME, and retained screenshots
  - Setup: Capture `BarterWindow` (Tier-1 & Tier-2) and `AuctionHouse` (Live Bidding, Lot Settled, Final Summary) across `1280×720` (`75%`/`100%`) and `1920×1080` (`75%`/`100%`/`150%`) in active M1 UI strings plus synthetic +40% label-length and Vietnamese stacked-diacritic overflow verification (deferring live VI/EN/en_PSEUDO .po screenshot sweeps to m3-localization), plus Reduced Motion and Coblis check
  - Verify: Zero clipping/horizontal scrollbars; `>= 16 px` text & `>= 32×32 px` hit targets at `>= 100%`; `#1B120C`/`#2A1A12` recessed trough (`>= 3:1`); `#6E4600` on-parchment amber; zero `#84191B` on buttons; IME suppresses single-letter hotkeys in Boot & Custom Bid fields; 5-step `Esc` stack, `LT`/`RT` tabs, and `R3` Inspect mode work; `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE` active; `PlaceholderArt` shown on missing medallions
  - Pass condition: Retained PNGs in `production/qa/evidence/` pass visual & contrast inspection with zero defects

- **AC-4**: Frame budget and `ADR-0006` / `ADR-0005` compliance
  - Setup: Run `tests/integration/ui/ui_barter_and_auction_house_test.gd`, `tests/integration/ui/ui_frontend_rule_test.gd`, and `tests/integration/ui/ui_no_builtin_tooltips_test.gd`
  - Verify: Read-only browsing leaves `to_dict()` and `session.rng` bit-identical; closing `BarterWindow` mid-appraisal has `0` frames `> 16.7 ms`; zero banned symbols or built-in tooltip calls
  - Pass condition: All three integration test suites exit `0`

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- UI: Retained windowed screenshots in `production/qa/evidence/barter-window-desktop.png` (`1920×1080`), `production/qa/evidence/barter-window-compact-720p.png` (`1280×720`), `production/qa/evidence/barter-window-tier1.png` (`1920×1080`), `production/qa/evidence/auction-house-live-and-summary.png` (`1920×1080` live floor), `production/qa/evidence/auction-house-settled.png` (`1920×1080` Lot Settled `A3s`), `production/qa/evidence/auction-house-summary.png` (`1920×1080` Final Settlement Summary `A3f`), and `production/qa/evidence/auction-house-compact-720p.png` (`1280×720` compact) — all visually inspected via `read_file` with zero clipping, zero text collapse, recessed-trough `#1B120C` Fairness Meter contrast, Burnished Antique Gold primary `CommitButton`s (zero Cinnabar `#84191B`), and `PlaceholderArt` fallbacks verified.
- Automated suites (Godot 4.7.1 headless GdUnit4, exit code `0`, `0` errors, `0` failures, `0` orphans):
  - `tests/integration/ui/ui_barter_and_auction_house_test.gd`: `6/6` passed (covers AC-1..AC-4, non-blocking `BackgroundCall` mid-appraisal close/history discard frame budget `<= 16.7 ms`, `ADR-0006` `to_dict()` + `rng` bit-identity, +40% & Vietnamese diacritic overflow, 5-step `Esc` stack, `R3` Inspect mode, IME guard, `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE`, zero non-SpinBox `Timer`s).
  - `tests/integration/ui/ui_market_window_test.gd`: `7/7` passed (`build_ms=86.25`, `tooltip_ms=0.065`).
  - `tests/integration/ui/ui_frontend_rule_test.gd`: `2/2` passed.
  - `tests/integration/ui/ui_no_builtin_tooltips_test.gd`: `1/1` passed.
  - `tests/unit/ui/ui_character_window_test.gd`: `37/37` passed.
  - Combined total: `53/53` test cases passed (`0` errors, `0` failures, `0` orphans).

**Status**: [x] Verified (Run result: OBSERVED — 2026-12-01)

---

## Dependencies

- Depends on: `production/epics/m1-market-economy/story-009-ui-prerequisites-spirit-stone-format-and-market-window.md`
- Unlocks: None
