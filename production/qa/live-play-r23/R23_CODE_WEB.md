# Wave 23 Web/UI Code-Delta Verification Audit

- **Auditor:** Wave 23 Web/UI Code-Delta Verification Auditor (blind, read-only)
- **Scope:** All 67 modified TS/TSX production files across Wave 22 lanes `w22-w1`..`w22-w5` (`production/qa/live-play-r22/PLAN_W22_WEB.md`) plus immediate Web and Rust wire-contract call sites.
- **Headline Counts:** `COUNTS: P0=0 P1=2`
- **Static Hygiene Check (67 Wave 22 src files):** `0` files `> 600` LOC, `0` CR bytes, `0` `as any`, `0` `three` imports in `ui/**`, `0/85` residual disabled `<button>` direct tooltip spreads across all 33 target files.

---

## 1. Reproducible P0 & P1 Findings (`P0=0`, `P1=2`)

### R23-WEB-P1-01 — Non-modal `GodModeDrawer` (`aria-modal="false"`) permanently freezes Fight playback at `0.0s` and locks Đạo Đồ canvas interaction

- **Severity:** **P1** (regression / incomplete closure of `W22-WEB-P1-01` interacting with `W22-WEB-P1-04`)
- **Exact File & Lines:**
  - `v2/apps/web/src/ui/windows/fight/fight_screen_helpers.ts:164-171` (`hasBlockingFightOverlay`, specifically `L168`)
  - `v2/apps/web/src/ui/windows/fight/use_fight_playback.ts:173, 297` (Wave 22 33ms tick pause & Fight hotkey guard calling `hasBlockingFightOverlay()`)
  - `v2/apps/web/src/ui/windows/dao_do/dao_screen_helpers.ts:275-282` (`hasBlockingDaoOverlay`, specifically `L279`, gating `v2/apps/web/src/ui/windows/dao_do/use_dao_scene.ts:117`)
  - `v2/apps/web/src/ui/windows/wiki/route.tsx:155` (`F1` close-Wiki guard matching bare `[role="dialog"]`)
  - `v2/apps/web/src/ui/overlays/GodModeDrawer.tsx:221-222` (`role="dialog" aria-modal="false"`)
  - `v2/apps/web/src/ui/shell/shell_nav_effects.ts:340-360` & `v2/apps/web/src/ui/shell/ShellWindowHosts.tsx:266-277` (full-screen open closes `places_panel` only, keeping non-modal `god_mode` mounted)
- **Root Cause:**
  Wave 22 (`W22-WEB-P1-01`) made `GodModeDrawer` (`god_mode`) non-blocking across `overlay_registry.ts:57-76`, `App.tsx:291-296`, `ShellWindowHosts.tsx:208-214`, `shell_nav_effects.ts:48,63,183,434`, and `use_shell_hotkeys.ts:147,469`, and updated `MODAL_BLOCKER_SELECTOR` in `render/map/map_input.ts:24` to `[role="dialog"]:not([aria-modal="false"])`. Wave 22 (`W22-WEB-P1-04`) also added `if (hasBlockingFightOverlay()) return;` directly inside the 33ms Fight playback timer (`use_fight_playback.ts:173`). However, `hasBlockingFightOverlay()` (`fight_screen_helpers.ts:168`), `hasBlockingDaoOverlay()` (`dao_screen_helpers.ts:279`), and `wiki/route.tsx:155` were NOT updated with `:not([aria-modal="false"])`, so they still match `GodModeDrawer`'s `role="dialog" aria-modal="false"` element.
- **Exact User-Reproducible Trigger:**
  1. **Fight playback freeze:** Enter Observer Mode -> press `G` (or click `Thiên Đạo` on `ObserverClockBar`) to dock `GodModeDrawer` open -> either (a) press `Space` / click `1x` (works with `GodModeDrawer` open per `W22-WEB-P1-01`) until a duel pops `SeasonPauseBanner` and click `Spectate` (`HudOverlaysMount.tsx:313`), or (b) click `Journal` in `GodModeDrawer`'s header (`GodModeDrawer.tsx:246`) and click `Replay` on any pinned duel (`ObserverJournalOverlay.tsx:404-405` closes `observer_journal` and opens `fight`).
  2. **Đạo Đồ canvas lock:** With `GodModeDrawer` open in Observer Mode, open any character (`Character Finder` -> click any NPC -> `Equipment` tab -> `Open Đạo Đồ`, `CharacterEquipmentTab.tsx:86`).
  3. **Wiki `F1` toggle-close blocked:** With `GodModeDrawer` open, press `F1` to open Wiki (succeeds per `W22-WEB-P1-01`), then press `F1` again to close Wiki.
- **Exact Broken Behavior:**
  - In `FightScreen`, `hasBlockingFightOverlay()` returns `true` on every 33ms tick (`use_fight_playback.ts:173`): **combat playback freezes permanently at `0.0s`** (Play/Pause and Restart cannot advance time, audio/VFX never step, and `Space`/`R`/`1-4`/`L` hotkeys at `use_fight_playback.ts:297` are completely dead). Neither `G` (`use_shell_hotkeys.ts:421` blocks while `fullScreenState.visible`) nor `Esc` (`inFight` opens Settings) dismisses `GodModeDrawer`.
  - In `DaoDoScreen`, `hasBlockingDaoOverlay()` returns `true` (`use_dao_scene.ts:117`), **completely disabling Đạo Đồ canvas panning, zooming, hover tooltips, and node clicks**.
  - In `Wiki`, pressing `F1` fails to close Wiki (`wiki/route.tsx:155` returns early because `modalOpen === true`).
- **Required Fix:**
  Update `[role="dialog"]` to `[role="dialog"]:not([aria-modal="false"])` in `fight_screen_helpers.ts:168`, `dao_screen_helpers.ts:279`, and `wiki/route.tsx:155` (matching `render/map/map_input.ts:24`).

---

### R23-WEB-P1-02 — Talismans Tab 1 `sumQualifyingTalismanMaterialsLt` hard-disables `Inscribe & Seal` for valid materials whose `ItemRecord.rarity` is `None` (`ItemCardDto.rarity === 0`)

- **Severity:** **P1** (regression introduced by `W22-WEB-P1-12` blocking valid crafting)
- **Exact File & Lines:**
  - `v2/apps/web/src/ui/windows/talismans/talisman_logic.ts:154-169` (`sumQualifyingTalismanMaterialsLt`, specifically `L164`: `if (it.rarity < minRarity) continue;`)
  - `v2/apps/web/src/ui/windows/talismans/TalismanDrawCanvas.tsx:136-144, 354-361, 444` (`missingQualifyingMat` hard-disabling `btn-talisman-inscribe`)
  - Wire-contract mismatch with `v2/crates/sim-session/src/views/character_inventory.rs:438` (`rarity: it.rarity.unwrap_or(0) as i32`) vs authoritative craft validator `v2/crates/sim-session/src/ticker/talisman_inputs.rs:251-254` (`let rar = it.rarity.or_else(|| mat_def.map(|m| i64::from(m.rarity))).unwrap_or(1);`)
  - Unset-rarity material sources: 6/6 material items in `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json` (including `i15866` `Hàn Ngọc` 35 LT on `p1188` at `l222` and `i15918` `Tinh Thiết` 15 LT on `p1254` at `l385`), `v2/crates/sim-session/src/actions/sects_shop.rs:519`, and `v2/crates/sim-session/src/actions/story_ops.rs:297`.
- **Root Cause:**
  `W22-WEB-P1-12` gated Tab 1 `Inscribe & Seal` behind `ownedQualifyingMatLt < drawPreview.requiredMatValueLt`, where `sumQualifyingTalismanMaterialsLt` skips every material with `it.rarity < minRarity` (`minRarity = 1` for T1). However, in Rust `WorldDb`, material records imported from Godot saves (`y200_prestate.json`) or created without explicit instance rarity (`sects_shop.rs:519`, `story_ops.rs:297`) have `it.rarity == None`, which `character_inventory.rs:438` serializes as `ItemCardDto.rarity = 0`. Meanwhile, Rust's `smart_pick_talisman_inputs` (`talisman_inputs.rs:251-254`) resolves missing instance rarity from `items_materials.json` (e.g. `han_ngoc` -> rarity `2`, `tinh_thiet` -> rarity `1`) or defaults to `1` — so Rust accepts the material while Web discards it as rarity `0`.
- **Exact User-Reproducible Trigger:**
  1. Load the default Y200 world (`y200_prestate.json`).
  2. Travel to `l222` (`p1188` Mâu Hồng Sa) or `l385` (`p1254` Xa Đà Linh) and perform `Barter -> Tier-1 -> Buy Tier-1 (×1)` (`op_barter_tier1`, `world_misc_auction.rs:195`), which transfers their sole Tier-1 item (`i15866` `Hàn Ngọc`, `value: 35`, `qty: 1`, `rarity: None`, or `i15918` `Tinh Thiết`, `value: 15`, `qty: 1`, `rarity: None`) directly to the player.
  3. Open `Talismans` (`T`) -> Tab 1 (`1. Draw`) and select any known T1 talisman pattern (`requiredMatValueLt: 10 LT`, `minMatRarity: 1`).
- **Exact Broken Behavior:**
  - `InventoryView` emits `i15866` / `i15918` with `rarity: 0` (`character_inventory.rs:438`).
  - `sumQualifyingTalismanMaterialsLt` (`talisman_logic.ts:164`) skips the item (`0 < 1`) and returns `0`.
  - `TalismanDrawCanvas.tsx:354-361` shows **`Materials Required: 0 / 10 LT (rarity >= 1)`** in red, and **`btn-talisman-inscribe` (`Inscribe & Seal (1 season)`) at `TalismanDrawCanvas.tsx:444` is hard-disabled** with refusal tooltip `"Requires 10 LT in rarity >= 1 materials (you have 0 LT)."` even though the player owns `35 LT` (`Hàn Ngọc`) or `15 LT` (`Tinh Thiết`) of qualifying materials and Rust `DrawTalisman` (and Tab 2 `Arsenal`'s `Draw`) succeeds.
- **Required Fix:**
  In `sumQualifyingTalismanMaterialsLt` (`talisman_logic.ts:164`), treat `it.rarity <= 0` as effective rarity `1` (`const effectiveRarity = it.rarity > 0 ? it.rarity : 1;`, matching `talisman_inputs.rs:254`'s `.unwrap_or(1)` — and/or hydrate `it.rarity` from `gd.items_materials` in `character_inventory.rs:438` so higher-rarity materials like `han_ngoc` also count accurately for T2+ tiers).

---

## 2. Wave 22 Fix-by-Fix Verification Matrix (`W22-WEB-P1-01`..`P1-14`)

| Wave 22 ID | Status | Verified Code & Notes |
|---|---|---|
| `W22-WEB-P1-01` | **PARTIAL (`R23-WEB-P1-01`)** | `map_input.ts:24`, `overlay_registry.ts:57-76`, `App.tsx:291-296`, `ShellWindowHosts.tsx:208-214`, `shell_nav_effects.ts:48,63,183,434`, `use_shell_hotkeys.ts:147,469`, `PlacesPanelOverlay.tsx:279` all closed cleanly; missed `[role="dialog"]:not([aria-modal="false"])` in `fight_screen_helpers.ts:168`, `dao_screen_helpers.ts:279`, `wiki/route.tsx:155`. |
| `W22-WEB-P1-02` | **VERIFIED CLOSED** | `web_autosave_helpers.ts:18,174-205` (`60_000ms` timeout + unconditional `onBumpRevision()` on `timeout` and all `MODAL_BLOCKER_DOMAIN_CODES`); `session_mutation_queue.ts:52-116` localized blockers; `use_view.ts:190-200,276-291` retries `timeout`/`busy` without poisoning `errorByKey`. |
| `W22-WEB-P1-03` | **VERIFIED CLOSED** | `full_screen_host.ts:174,378-386` (`isFullScreenF1Locked`), `use_shell_hotkeys.ts:318-331`, `ShellWindowHosts.tsx:531`, and `FightScreen.tsx:396-400` cleanly unblock post-fight `Wiki (F1)` while still blocking `F1` during active live combat (`backVisible: false`). |
| `W22-WEB-P1-04` | **VERIFIED (interacts with `R23-WEB-P1-01`)** | `FightScreen.tsx:161,267,275,281,326,340` & `use_fight_playback.ts:53-70,173,210,255-282` eliminate the `isEnded`/`playingRef` single-`Esc` race and pause combat behind modal Settings; see `R23-WEB-P1-01` for non-modal `god_mode` tick freeze. |
| `W22-WEB-P1-05` | **VERIFIED CLOSED** | `tooltip_chain.ts:127-132,375-378`, `shell_nav_effects.ts:40-48`, `TooltipLayer.tsx:196-265,370,412`, `tooltip_layout.ts:154-207`, `WindowTooltipPortal.tsx:120-137,179,199,232,349,396-403` cleanly handle nav dismiss, unmount watchdog, smart `pointerEvents` preserving interactive hover-retention, and trigger/`[role="tablist"]` `avoidRects`. |
| `W22-WEB-P1-06` | **VERIFIED CLOSED** | Full AST/tag scan across `v2/apps/web/src/**/*.tsx` confirmed `0/85` remaining disabled `<button>` controls with direct `createTooltipTriggerProps` / `useTooltipTrigger` spreads across all 33 target files (`w22-w2`..`w22-w5`). |
| `W22-WEB-P1-07` | **VERIFIED CLOSED** | `character_styles.ts:168-169` (`minHeight: 112, flex: "1 0 auto"`) and `CharacterOverviewCongPhapCard.tsx:270-271` (`minHeight: 16, flexShrink: 0`) eliminate the 5px vertical clip across all locales. |
| `W22-WEB-P1-08` | **VERIFIED CLOSED** | `inventory_helpers.ts:43-93,266-312,438-445`, `inventory/route.tsx:369`, `InventoryEquipmentStrip.tsx:150,203,229`, `InventoryDetailPane.tsx:90-96,434` add full `zh` strings (`Manual` -> `"功法"`, not `"手动"`) and localize/deduplicate footer `equipped_slot`. |
| `W22-WEB-P1-09` | **VERIFIED CLOSED** | `rankings/route.tsx:167-180,498` removes `loading="lazy"`, sets `decoding="sync"`, and warms the top 20 visible portrait URLs (`RankingsPodiumAndTable.tsx:128` already eager). |
| `W22-WEB-P1-10` | **VERIFIED CLOSED** | `talisman_helpers.ts:238` + `talismans/route.tsx:287-311` switch header chips to `var(--ttd-lacquer-header)` (`#24150e`, un-remapped inside `.ttd-parchment-window`) with `var(--ttd-gold-text)` (`#e8d9b5`). |
| `W22-WEB-P1-11` | **VERIFIED CLOSED** | `dao_filters.ts:158-163,324` distinguishes base vs increased regen stats and passes localized `areaLabel` into `BreakdownTable`; `MasteryPopover.tsx:14-27,99-108,137,148-156,174` formats group/mastery IDs cleanly. |
| `W22-WEB-P1-12` | **REGRESSION (`R23-WEB-P1-02`)** | `talismans/route.tsx:86,390` clears `cmdStatus` on tab switch and `TalismanDrawCanvas.tsx:354-361` shows `Materials Required`; however, `talisman_logic.ts:164` rejects `rarity === 0` (`ItemRecord.rarity == None`) materials that Rust accepts (`R23-WEB-P1-02`). |
| `W22-WEB-P1-13` | **VERIFIED CLOSED** | `AuctionMetaBar.tsx:56-85,161-177` and `AuctionLiveStage.tsx:314-480` replace all 8 native `title=` tooltips with wrapped Rosewood triggers and apply `AUCTION_DISABLED_CONTROL_STYLE` (`opacity: 0.52`) to disabled `Claim Box`. |
| `W22-WEB-P1-14` | **VERIFIED CLOSED** | `barter/route.tsx:98,141,175,340-348,377` clears stale error on partner switches and shows non-error auto-switch notice; `BarterFooterBar.tsx:130-191,412-435` aligns Tier-1 copy with Rust NPC-stock purchase semantics. |
