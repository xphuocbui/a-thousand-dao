# Wave 22 Web/UI Interrogation, Deduplication & Disjoint Lane Plan

- **Prepared by:** Wave 22 Web/UI Interrogation & Consolidation Lead
- **Inputs audited (7 reports):**
  - `production/qa/live-play-r22/R22_CODE_WEB.md` (`P0=0, P1=4, P2=4`)
  - `production/qa/live-play-r22/R22_LP01.md` (`P0=0, P1=3, P2=4`)
  - `production/qa/live-play-r22/R22_LP02.md` (`P0=0, P1=4, P2=4`)
  - `production/qa/live-play-r22/R22_LP03.md` (`P0=0, P1=3, P2=5`)
  - `production/qa/live-play-r22/R22_LP04.md` (`P0=0, P1=3, P2=4`)
  - `production/qa/live-play-r22/R22_LP05.md` (`P0=0, P1=1, P2=7`)
  - `production/qa/live-play-r22/R22_LP06.md` (`P0=0, P1=3, P2=4`)
- **Cross-checked against:** `production/qa/live-play-r22/R22_CODE_RUST.md`, live TS/TSX/CSS under `v2/apps/web/src/**`, live Rust under `v2/crates/sim-session/src/**`, and live execution of `v2/edge/sim-wasm/pkg/sim_wasm.js` against `y200_prestate.json`.
- **Headline counts:** `VERIFIED_WEB: P0=0 P1=14 DROPPED=34 LANES=5`
  - **Raw inputs:** `0` P0, `21` raw P1, `32` raw P2, `0` P3.
  - **Reproducible canonical Web P1s:** **`14`** (from `19` raw Web P1s after merging `5` duplicates).
  - **Dropped / excluded from Web lanes:** **`34`** (`2` strictly Rust-owned live-play P1s deferred to `PLAN_W22_RUST.md` + `32` P2s dropped per strict user mandate, including `1` disproven false positive `LP-01 P2-1`). Zero P2 and zero P3 scope creep.

---

## 1. Strict Rust-vs-Web Ownership Verification (Zero Conflict with `PLAN_W22_RUST.md`)

Every live-play P1 that touches simulation data or wire replies was inspected on BOTH the Rust (`v2/crates/sim-session/src/**`) and Web (`v2/apps/web/src/**`) sides:

| Finding | Source Report | Authoritative Owner | Proof / Exact Files |
|---|---|---|---|
| Raw `"event_waiting"` in red toast banner | `LP-01 P1-2` | **RUST ONLY** (`PLAN_W22_RUST.md` P1-S3) | `v2/crates/sim-session/src/actions/guards.rs:116` (+ 6 handlers in `actions/{economy,sects,refining_talisman_guards,world_misc_auction}.rs`) emits `("event_waiting", "event_waiting")`. *(Note: Web Lane `w22-w1` separately fixes `LP-01 P1-3` by adding `event_waiting`/`mercy_waiting`/`perk_waiting`/`life_over` to `formatPendingRewardBlockerMessage` so `executeAdvanceSeasonRpc` ALWAYS bumps revision on modal blockers and never strands a stale HUD; Rust P1-S3 remains authoritative for wire prose — zero conflict.)* |
| Raw `"breakthrough: enabled=true"` debug ack in Talismans Tab 3 | `LP-02 P1-2` | **RUST ONLY** (`PLAN_W22_RUST.md` P1-S4) | `v2/crates/sim-session/src/actions/refining_talisman_guards.rs:545, 642-646, 694` returns `format!("{context}: enabled=true")` as `ActionAck.message`. Web merely renders `reply.message`. Deferred strictly to Rust. |
| `stat-year-season` stuck on `Spring, year 1202` after Turn 1 mutated cultivation & lifespan | `LP-01 P1-3` | **WEB ONLY** (`w22-w1`) | Verified empirically by running `v2/edge/sim-wasm/pkg/sim_wasm.js` on `y200_prestate.json`: Turn 1 (`run_turn_verb: cultivate`) returns `SeasonReport { year: 1202, season: 1, blocker: Event }` and `world_summary()` returns `{ year: 1202, season: 1 }` (`Summer, year 1202`), `age: 18.25` (`101y left`), `tu_vi: 1.76` (`2%`). Bug is 100% Web (`web_autosave_helpers.ts:173-198`, `session_mutation_queue.ts:52-68`, `client/use_view.ts:263-281`): `30s` RPC timeout / unhandled `event_waiting` throws WITHOUT calling `onBumpRevision()`, leaving `world_summary` trapped on stale `exactCache` (`Spring, year 1202`) and `HudOverlaysMount` never fetching `pending_modal` (proven by `19_after_turn5.png` showing `id: "runtime-error"` `seal_way_keystoned.png` instead of `pending-event` `win_news.png`, while `playerViewState` re-fetched post-turn `101y left` / `2%` after its earlier in-flight fetch was aborted by `isBusy`). |
| Đạo Đồ tooltips leak `El Tho` / `El Thuy`, dup `Health Regen %`, raw `ailment curse (5)` | `LP-02 P1-3` | **WEB ONLY** (`w22-w4`) | All 3 defects live in Web TS: (1) `dao_filters.ts:158-159, 162-163` maps BOTH `health_regen_pct` & `health_regen_inc_pct` (and `linh_luc_regen_pct` & `linh_luc_regen_inc_pct`) to identical labels; (2) `dao_filters.ts:324` passes raw `source_key: area` (`"el:tho"`, `"el:thuy"`) to `BreakdownTable` instead of localized `areaLabel` (`L266`); (3) `MasteryPopover.tsx:117` renders `{g.id.replace(/_/g, " ")}` and `L84-86, 133-135, 164` render raw `active_mastery_id` / `group_id`. *(Rust's `sim-session/src/views/tooltips.rs:444-456` wire-tooltip slug cleanup is a separate Rust P2 — zero conflict.)* |
| Talismans Tab 1 `5 LT` preview vs `10 LT` material floor & stale error banner | `LP-02 P1-4` | **WEB ONLY** (`w22-w4`) | Rust `talisman_inputs.rs:319-324` + `assets/data/crafting_talismans.json:27-39` legitimately require BOTH qualifying materials (`V_mat_talisman = [10, 55, 300, 1600, 9000] LT`, `min_rarity = [1, 2, 3, 4, 4]`) AND ink fee (`ceil(V_mat * 0.44) = 5 LT` for T1). Web (`talisman_logic.ts:83-128`, `TalismanDrawCanvas.tsx`, `talismans/route.tsx:94,125,396`) hid the `10 LT` material requirement, left `Inscribe & Seal` enabled with `0` qualifying materials, and failed to clear `cmdStatus` on tab switch. |
| Barter Tier-1 stale error on auto-switch, misleading player-satchel vs NPC-buy copy, and missing specialist pre-badge | `LP-04 P1-3` | **SPLIT: WEB (`w22-w5`) + RUST DTO NOTE** | **Web owns:** (1) `barter/route.tsx:167-172, 341-348, 379` fails to clear `cmdStatus` on auto-switch & manual partner switch, stranding `Sài Thanh Phong`'s red error across `Ông Định Hóa`'s screen; (2) `BarterFooterBar.tsx:65-145` (`BarterTier1Pane`) lists the player's own satchel (`invQuery`) alongside `"Buys 1 tier-1 item(s)..."` copy even though Rust `op_barter_tier1` (`world_misc_auction.rs:26-215`) spends player LT to buy an NPC's Tier-1 stock. **Rust cross-ref for `PLAN_W22_RUST.md`:** `sim-session/src/views/craft_abode_extra.rs:150-162` (`BarterDetailView` / `BarterPeerDto`) does not yet emit `tier1_capable` / `tier2_only` / `tier1_partner_ids` (fields Web's `barter_helpers.ts:20-37` already reads); adding those fields in Rust automatically enables pre-click specialist badges with zero Web conflict. |

---

## 2. Canonical Verified Web/UI P1 Registry (P0=0, P1=14)

| ID | Source Report(s) | Summary & Verified Root Cause | Assigned Lane |
|---|---|---|---|
| **W22-WEB-P1-01** | `CODE-WEB P1-1` | Non-modal `GodModeDrawer` (`god_mode`) & `PlacesPanelOverlay` (`places_panel`) block map input (`map_input.ts:23-24` `[role="dialog"]` matches both), Observer auto-advance (`App.tsx:296` `activeOverlays.length === 0`), `MapContextMenu` / `ToastStack` (`App.tsx:292` only excludes `"map_context"`), and `F1`/`P`/nav hotkeys (`GodModeDrawer.tsx:42` `zLayer: "modal"`, `shell_nav_effects.ts:48,63,182,414`). | `w22-w1-shell-session-fight` |
| **W22-WEB-P1-02** | `LP-01 P1-3` | `stat-year-season` stays stuck on `Spring, year 1202` and `event_modal` never auto-opens when Turn 1 times out at `30s` or subsequent turns hit `event_waiting` without calling `onBumpRevision()` (`web_autosave_helpers.ts:173-198`, `session_mutation_queue.ts:52-68`, `use_view.ts:263-281`). | `w22-w1-shell-session-fight` |
| **W22-WEB-P1-03** | `CODE-WEB P1-4` | Post-fight `Wiki (F1)` button (`FightPostHintCard`) is completely non-functional: `FightScreen.tsx:394-398` dispatches synthetic `F1` unconditionally dropped by `use_shell_hotkeys.ts:318-323` via `FULL_SCREEN_F1_LOCKED_KINDS.has("fight")` (`full_screen_host.ts:54-58`). | `w22-w1-shell-session-fight` |
| **W22-WEB-P1-04** | `LP-03 P1-1` | Single `Esc` from ended Fight / `AutopsyPanel` races with stale `onFightEsc` closure (`isEnded` React state vs synchronous `tMsRef`) and `playingRef` desync (`FightScreen.tsx:339-344`, `use_fight_playback.ts:183, 242-259`), falling through to `Settings` modal (leaving `FullScreenHost` `inert` and playback ticking behind `Settings`). | `w22-w1-shell-session-fight` |
| **W22-WEB-P1-05** | `LP-03 P1-3`, `LP-04 P1-1`, `LP-05 P1-01` *(3 merged)* | **TooltipChain / WindowTooltipPortal architectural cluster:** (a) sticky locked/hovered tooltips bleed across window transitions (`TooltipLayer.tsx:223` `subtree: false`, missing `closeAllRegisteredTooltipChains()` on window push/back/forward/close); (b) unlocked informational hover tooltips unconditionally set `pointerEvents: "auto"` (`TooltipLayer.tsx:386`) and intercept real clicks on adjacent tabs/buttons; (c) clicking hovered links/cards unmounts triggers without `onMouseLeave`, orphaning `pointerHit.source` (`WindowTooltipPortal.tsx:192`) forever. *(See Section 3 for full architecture.)* | `w22-w2-tooltip-core-wrap` *(+ shell nav event emit in `w22-w1`)* |
| **W22-WEB-P1-06** | `CODE-WEB P1-2` *(expanded by full scan: 85 buttons / 33 files)* | Direct Rosewood tooltip spreads on disabled `<button>` controls fail silently in Chromium (which suppresses `mouseenter`/`mouseleave`/`focus`/`blur`/`keydown` on disabled buttons). Full AST/tag scan verified **85 disabled `<button>` instances across 33 TSX files** (including conditional spreads and `useTooltipTrigger` variables missed by the initial 48/19 regex scan). | Distributed strictly disjointly: `w22-w2` (24 files), `w22-w3` (3 files), `w22-w4` (4 files), `w22-w5` (2 files) |
| **W22-WEB-P1-07** | `LP-01 P1-1`, `LP-06 P1-3` *(2 merged)* | Character Overview `CÔNG PHÁP` / `功法` manual names (`Huyền Hoàng Công`) and `"Empty"`/`"Trống"`/`"空槽"` labels vertically clipped to `5px` height in all 3 locales: `charCongPhapCardStyle` (`character_styles.ts:168`) uses `minHeight: 96, flex: 1` (`flex-basis: 0%`), leaving `5px` after padding+header+64px icon, and the `overflow: hidden` name `<span>` (`CharacterOverviewCongPhapCard.tsx:273`) shrinks to `5px`. | `w22-w3-char-inv-rankings` |
| **W22-WEB-P1-08** | `CODE-WEB P1-3`, `LP-06 P1-1`, `LP-06 P1-2` *(3 merged)* | Inventory l10n & `zh_CN` cluster: (a) `INVENTORY_CATEGORIES` (`inventory_helpers.ts:43-93`) and `PAPERDOLL_SLOTS` (`L266-312`) omit `zh`, leaving `"Manuals"`, `"Armor"`, `"Ring / Jade"`, `"Relic"` in English and mis-translating `"Manual"` -> `"手动"` ("hand-operated") via `zh_CN.po:13331` (`ui.talisman.manual_pick_tag`) reverse lookup instead of `"功法"`; (b) `InventoryDetailPane.tsx:89-92, 432` uses English-only `humanizeSlug(item.equipped_slot)`, breaking dedup and leaking `Công pháp · Manual` / `功法 · Manual` in `vi`/`zh_CN`. | `w22-w3-char-inv-rankings` |
| **W22-WEB-P1-09** | `LP-03 P1-2` | `Rankings` above-the-fold rows `#4–#9` render solid blank dark circles for `>=1.5s` on initial open: `rankings/route.tsx:483` sets `loading="lazy" decoding="async"` inside transformed `VirtualList` rows and `L116` omits visible row portraits from `warmImageUrls`. | `w22-w3-char-inv-rankings` |
| **W22-WEB-P1-10** | `LP-02 P1-1` | Talismans (`T`) header summary chips unreadable (`1.24:1` contrast): `talismans/route.tsx:283` pairs `backgroundColor: "var(--ttd-recess)"` (remapped to `#d4c39b` inside `.ttd-parchment-window`, `rosewood.css:366`) with `color: "var(--ttd-gold-text)"` (`#e8d9b5`). | `w22-w4-daodo-talismans` |
| **W22-WEB-P1-11** | `LP-02 P1-3` | Đạo Đồ (`D`) node tooltips & Mastery popover leak `El Tho`/`El Thuy` (`dao_filters.ts:324`), duplicate `Health Regen %` / `Qi Regen %` labels (`dao_filters.ts:158-159, 162-163`), and raw lowercase `ailment curse (5)` / raw `active_mastery_id` (`MasteryPopover.tsx:84-86,117,133-135,164`). | `w22-w4-daodo-talismans` |
| **W22-WEB-P1-12** | `LP-02 P1-4` | Talismans (`T` Tab 1 `Draw`) shows only `Est. Ink Cost: 5 LT` while hiding the `10 LT` qualifying materials requirement (`V_mat_talisman` + `min_rarity`), leaves `Inscribe & Seal` enabled with `0` qualifying materials, and fails to clear `cmdStatus` on tab switch (`talisman_logic.ts`, `TalismanDrawCanvas.tsx`, `talismans/route.tsx`). | `w22-w4-daodo-talismans` |
| **W22-WEB-P1-13** | `LP-04 P1-2` | Auction (`U`) retains 8 native HTML `title=` tooltips (`AuctionMetaBar.tsx:129,159`, `AuctionLiveStage.tsx:334,351,376,422,433,459`) and leaves disabled `Claim Box (0/0)` at bright `opacity: 1` (missing `AUCTION_DISABLED_CONTROL_STYLE`). | `w22-w5-trade-auction-barter` |
| **W22-WEB-P1-14** | `LP-04 P1-3` | Barter (`More... -> Barter`) strands stale red error banner across auto-switched & manually switched partners (`barter/route.tsx:167-172,341-348,379`) and `BarterTier1Pane` (`BarterFooterBar.tsx:65-145`) mixes player satchel inventory listing with `"Buys 1 tier-1 item(s)"` NPC-purchase copy. | `w22-w5-trade-auction-barter` |

---

## 3. Architectural Design for `W22-WEB-P1-05` & `W22-WEB-P1-06` (TooltipChain / WindowTooltipPortal Zero-Regression Fix)

This design resolves `LP-03 P1-3`, `LP-04 P1-1`, `LP-05 P1-01`, and `CODE-WEB P1-2` together while **100% preserving mouse-move retention onto interactive tooltips** (`Open in wiki` button, nested `[[link]]` hover chains in Đạo Đồ, Wiki, Character, Inventory, etc.):

1. **Cross-Chain Auto-Dismiss on Navigation & Drawer Lifecycle (`LP-03 P1-3`):**
   - `ui/tooltip/tooltip_chain.ts`: Export `closeAllRegisteredTooltipChains()` iterating `registeredTooltipChains` and invoking every chain's `closeAll()` (`map`, `window`, `dao_do`, etc.).
   - `ui/shell/shell_nav_effects.ts` (owned by `w22-w1` — zero overlap with `w22-w2`): On EVERY window navigation (`push`, `back`, `forward`, `close`), full-screen `open`/`close`/`suspend_for_wiki`, and overlay open, dispatch `window.dispatchEvent(new CustomEvent("ttd:shell-nav"))` alongside existing `closeAllWindowTooltips()`.
   - `ui/tooltip/TooltipLayer.tsx` & `ui/components/WindowTooltipPortal.tsx` (owned by `w22-w2`):
     - Subscribe to `"ttd:shell-nav"` and call `closeAllRegisteredTooltipChains()` + `resetPointerHit()`.
     - Replace `TooltipLayer.tsx:221-225`'s broken `rootObserver.observe(root, { childList: true, subtree: false })` with a targeted observer tracking `[data-testid="window-host-drawer"]` and `[data-testid="full-screen-host"]` mount/unmount and `data-window-kind`/`data-window-subject` changes (so even direct DOM/test transitions without `"ttd:shell-nav"` immediately dismiss stale tooltips on ALL chains!).

2. **Trigger-Unmount Watchdog & Click-Through Dismissal (`LP-05 P1-01`):**
   - `ui/components/WindowTooltipPortal.tsx` & `ui/tooltip/use_tooltip_trigger.ts`:
     - Capture `activeTriggerEl: Element | null` from `ev.currentTarget` inside `hoverWindowTooltip(...)`.
     - In `startClock()`'s 60ms tick (`WindowTooltipPortal.tsx:148-165`), before `chain.advance(...)`: if `pointerHit.level < 0 && pointerHit.source.length > 0 && activeTriggerEl !== null && !activeTriggerEl.isConnected`, immediately clear `activeTriggerEl = null`, reset `pointerHit`, and call `chain.sourceGone(prevSource)` (closes unlocked tooltips instantaneously when a clicked Wiki row / News item / Finder card / tab unmounts!).
     - In `tooltip_chain.ts:370-405` (`TooltipChain.click`): when `!this.isLocked() && button === MOUSE_BUTTON_LEFT && sourceClickable`, call `this.closeAll()` and return `false` so clicking a clickable trigger (button, tab, list row, entity link) immediately dismisses its own unlocked hover tooltip while letting the real click execute uninterrupted!
     - In `WindowTooltipPortal.tsx:320-359` (`onOutsideMouseDown`): when `!chain.isLocked()` and the click target is outside `.ttd-tooltip-popover`, dismiss the unlocked tooltip (`chain.closeAll(); resetPointerHit();`) without consuming or preventing the click.

3. **Smart `pointerEvents` Gating Preserving Interactive Hover-Retention (`LP-04 P1-1`):**
   - In `ui/tooltip/TooltipLayer.tsx:335-390`:
     ```ts
     const hasInteractiveContent =
       level.locked ||
       view.wiki_slug !== null ||
       nodes.some((n) => n.kind === "link" && n.key !== view.key);
     ```
     Apply `pointerEvents: hasInteractiveContent ? "auto" : "none"` on card `idx`!
   - **Why this guarantees ZERO regression:**
     - **Pure informational unlocked tooltips** (`wiki_slug === null` and `0` markup links — e.g. `ui:economy:kpi:purse`, `ui:sect:kpi:treasury`, refusal tips, stat previews) render with `pointerEvents: "none"` while unlocked: clicks on adjacent buttons/tabs (`Overview | Great Sects | Diplomacy`, `(Breakdown)`) pass straight through cleanly and trigger click-dismissal above. Locking via `Q`/`F2` or middle-click sets `level.locked = true` -> flips `pointerEvents: "auto"` so `×` and lock controls remain clickable.
     - **Interactive unlocked tooltips** (`wiki_slug !== null` or containing `[[link]]`s — e.g. Đạo Đồ node cards with `Open in wiki`, Wiki previews, entity cards) keep `pointerEvents: "auto"`, preserving mouse-move retention onto `Open in wiki` and nested links!
   - In `ui/tooltip/tooltip_layout.ts` & `WindowTooltipPortal.tsx`: pass the hovered trigger's `DOMRect` plus any nearby `[role="tablist"]` rect into `avoidRects` so even interactive unlocked tooltips avoid spawning over tab strips or adjacent action buttons.

4. **Disabled-Button Tooltip Wrapping (`CODE-WEB P1-2` — 85 buttons / 33 files):**
   - Move `{...tipProps}` off disabled `<button>` onto a non-disabled wrapper `<span style={{ display: "inline-flex" }} {...tipProps}>` (or `style={{ display: "flex", width: "100%" }}` when the button fills a column/grid cell, e.g. `MarketDetailPane.tsx:361`, matching existing repo pattern in `MapContextMenu.tsx:44`, `AuctionLiveBanner.tsx:120`, `BarterFooterBar.tsx:379`).
   - Keep `disabled={...}`, `data-testid="..."`, `aria-label`, and `onClick` on the inner `<button>`.
   - Zero new cross-lane imports -> all 5 lanes compile and test 100% independently in parallel!

---

## 4. Five Strictly Disjoint Web Fix Lanes (ZERO Overlapping Writable Files)

All 5 lanes satisfy:
- **Zero overlapping writable files** (verified programmatically: `OVERLAPS: []`).
- **Zero cross-lane compile dependencies** (all 5 lanes can execute concurrently in parallel!).
- **Hard static hygiene gates on every edited/new TS/TSX file:** `<= 600` LOC, `0` CR bytes (strict LF), `0` `as any`, `0` raw `#hex`/`rgb()`/`hsl()` outside `theme/**`, `0` `three` imports in `ui/**`.
- **Verification per lane:** `npx tsc --noEmit` + `node --test v2/apps/web/tests/wave22_*.test.ts` + targeted existing regression suites in `v2/apps/web/tests/`.

### Lane Summary Table

| Lane ID | Model Tier | P1 IDs Owned | Writable Src Files | New Unit Test File | Tight-LOC Watchlist (`>=570`) |
|---|---|---|---:|---|---|
| **`w22-w1-shell-session-fight`** | Tier 0 (`neon-high`) | `P1-01`, `P1-02`, `P1-03`, `P1-04` (+ `ttd:shell-nav` emit for `P1-05`) | 14 | `v2/apps/web/tests/wave22_shell_session_fight.test.ts` | `ShellWindowHosts.tsx` (593), `App.tsx` (586), `use_shell_hotkeys.ts` (583) |
| **`w22-w2-tooltip-core-wrap`** | Tier 0 (`neon-high`) | `P1-05`, `P1-06` (24 files / 69 buttons) | 29 | `v2/apps/web/tests/wave22_tooltip_architecture.test.ts` | `AbodeHeaderActions.tsx` (590), `RefiningRecipesTab.tsx` (588), `WindowIconRail.tsx` (576), `sect/route.tsx` (571) |
| **`w22-w3-char-inv-rankings`** | Tier 1 (`helium-high`) | `P1-07`, `P1-08`, `P1-09`, `P1-06` (3 files / 3 buttons) | 9 | `v2/apps/web/tests/wave22_char_inv_rankings.test.ts` | `inventory_helpers.ts` (582), `inventory/route.tsx` (577) |
| **`w22-w4-daodo-talismans`** | Tier 1 (`helium-high`) | `P1-10`, `P1-11`, `P1-12`, `P1-06` (4 files / 10 buttons) | 8 | `v2/apps/web/tests/wave22_daodo_talismans.test.ts` | `talismans/route.tsx` (591) |
| **`w22-w5-trade-auction-barter`** | Tier 1 (`helium-high`) | `P1-13`, `P1-14`, `P1-06` (2 files / 3 buttons) | 7 | `v2/apps/web/tests/wave22_trade_auction_barter.test.ts` | *(all `<= 558` LOC)* |

*(Disabled-button partition total: `69 + 3 + 10 + 3 = 85` buttons across all `33` affected TSX files — 100% coverage with zero overlap.)*

---

### Lane 1: `w22-w1-shell-session-fight` (Tier 0 — `neon-high`)
- **P1s owned:** `W22-WEB-P1-01`, `W22-WEB-P1-02`, `W22-WEB-P1-03`, `W22-WEB-P1-04` (+ `ttd:shell-nav` emit supporting `W22-WEB-P1-05`).
- **Writable files (14 src + 1 test = 15 files):**
  - `v2/apps/web/src/render/map/map_input.ts` (414 LOC)
  - `v2/apps/web/src/App.tsx` (586 LOC — keep `<= 592` LOC by importing helper from `overlay_registry.ts`)
  - `v2/apps/web/src/ui/shell/overlay_registry.ts` (135 LOC)
  - `v2/apps/web/src/ui/shell/full_screen_host.ts` (416 LOC)
  - `v2/apps/web/src/ui/shell/shell_nav_effects.ts` (431 LOC)
  - `v2/apps/web/src/ui/shell/ShellWindowHosts.tsx` (593 LOC — replace local `NON_BLOCKING_OVERLAY_IDS` `Set` with import from `overlay_registry.ts` to REDUCE LOC to `~588`)
  - `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts` (583 LOC — keep `<= 590` LOC using exported helpers)
  - `v2/apps/web/src/ui/hud/web_autosave_helpers.ts` (224 LOC)
  - `v2/apps/web/src/ui/hud/session_mutation_queue.ts` (442 LOC)
  - `v2/apps/web/src/client/use_view.ts` (382 LOC)
  - `v2/apps/web/src/ui/overlays/GodModeDrawer.tsx` (519 LOC)
  - `v2/apps/web/src/ui/overlays/PlacesPanelOverlay.tsx` (475 LOC)
  - `v2/apps/web/src/ui/windows/fight/FightScreen.tsx` (537 LOC)
  - `v2/apps/web/src/ui/windows/fight/use_fight_playback.ts` (266 LOC)
  - `v2/apps/web/tests/wave22_shell_session_fight.test.ts` *(new)*
- **Exact implementation spec:**
  1. **`W22-WEB-P1-01` (Non-modal `god_mode` & `places_panel`):**
     - In `overlay_registry.ts`, export canonical `NON_BLOCKING_OVERLAY_IDS = new Set(["god_mode", "places_panel", "map_context"])`, `isBlockingOverlayId(id)`, and `hasBlockingOverlay(activeIds)` (and give `GodModeDrawer` `zLayer: "places"` or `"non_modal"` / filter via `hasBlockingOverlay` consistently across `shell_nav_effects.ts:48,63,182,414`, `use_shell_hotkeys.ts:146-148`, `ShellWindowHosts.tsx:213`, `App.tsx:291-296`).
     - In `App.tsx:291-296`, compute `hasBlockingOverlay` and `canAutoAdvanceRef` using `hasBlockingOverlay(session.activeOverlays.map((o) => o.id))` so `god_mode` and `places_panel` do NOT block map input, Observer auto-advance, `MapContextMenu`, or `ToastStack` (while `hideOnboardingHint` still hides the hint when `places_panel` is open so they don't overlap).
     - In `PlacesPanelOverlay.tsx:279`, add `aria-modal="false"` (matching `GodModeDrawer.tsx:222`).
     - In `render/map/map_input.ts:23-24`, update `MODAL_BLOCKER_SELECTOR` to `[role="dialog"]:not([aria-modal="false"])` (retaining `[data-testid="full-screen-host"]` so `wave13_7a_input_and_context.test.ts:291` passes!).
  2. **`W22-WEB-P1-02` (HUD stale calendar / timeout / blocker refresh):**
     - In `web_autosave_helpers.ts:173-198`: pass `{ timeoutMs: 60_000 }` on `advanceSeason` RPC (matching `executeImportY200`), AND call `deps.onBumpRevision()` whenever `advanceSeason` fails with timeout (`domainCode === "timeout"`) OR returns ANY modal blocker domain code (`event_waiting`, `mercy_waiting`, `perk_waiting`, `life_over`, `glimpse_waiting`, `tribulation_reward_waiting`) so `world_summary` (`stat-year-season`) and `pending_modal` (`EventDialogueModal` auto-open) ALWAYS resync with `SimHost`!
     - In `session_mutation_queue.ts:52-68`: extend `formatPendingRewardBlockerMessage` (or sibling helper) to map `event_waiting`, `mercy_waiting`, `perk_waiting`, and `life_over` to clean localized player guidance (`en`/`vi`/`zh_CN`) so `executeAdvanceSeasonRpc` treats them as clean stop-and-resync blockers rather than unbumped raw throws.
     - In `client/use_view.ts:263-281`: when `!reply.ok` and `reply.error.domainCode === "timeout"`, treat like transient retryable failure rather than permanently caching into `cache.errorByKey` for that revision.
  3. **`W22-WEB-P1-03` (Post-fight `Wiki (F1)`):**
     - In `full_screen_host.ts`, export `isFullScreenF1Locked(state)` returning `true` when `state.visible && (!isFullScreenBackVisible(state) || isFullScreenLocked(state) || (state.active?.kind !== "fight" && FULL_SCREEN_F1_LOCKED_KINDS.has(state.active?.kind ?? "")))` (preserves `FULL_SCREEN_F1_LOCKED_KINDS` export and blocks `F1` during live combat playback because `use_fight_playback.ts:233` sets `backVisible = false` during live combat and `true` when ended/paused!).
     - Use `isFullScreenF1Locked(s.fullScreenState)` in `use_shell_hotkeys.ts:318-323` and `canPushWikiNow` (`shell_nav_effects.ts:40-50`), and update `FightScreen.tsx:394-398` (`handleOpenWiki`) to work cleanly once `isEnded` is true (routing to Wiki `"combat"` via `suspend_for_wiki` so closing Wiki resumes the ended Fight cleanly!).
  4. **`W22-WEB-P1-04` (Single `Esc` from ended Fight / `AutopsyPanel`):**
     - In `FightScreen.tsx:339-344` (`handleSkipToEnd`) and `use_fight_playback.ts:183` (`nextMs >= pb.duration_ms`): set `playingRef.current = false` synchronously alongside `setPlaying(false)`.
     - In `use_fight_playback.ts:242-259`: read live refs (`tMsRef`, `playbackRef`, `logOpenRef`, `autopsyOpenRef`, `tabRef`) inside `onFightEsc` so pressing `Escape` immediately after `Skip` or end-of-bout checks `tMsRef.current >= Math.max(0, (playbackRef.current?.duration_ms ?? 1) - 15)` with zero React effect commit lag!
     - In `use_fight_playback.ts:141`: pause the 33ms tick whenever `hasBlockingFightOverlay()` is true so opening `Settings` mid-fight freezes combat instead of ticking underneath.
  5. **Shell navigation tooltip-dismiss signal (for `W22-WEB-P1-05`):**
     - In `shell_nav_effects.ts` & `use_shell_hotkeys.ts`: emit `window.dispatchEvent(new CustomEvent("ttd:shell-nav"))` on every `dispatchWindow({ type: "push" | "back" | "forward" | "close" })` and `dispatchFullScreen({ type: "open" | "close" | "suspend_for_wiki" })` alongside existing `closeAllWindowTooltips()`.
- **Regression test (`v2/apps/web/tests/wave22_shell_session_fight.test.ts`):**
  - Verifies `MODAL_BLOCKER_SELECTOR` excludes `[aria-modal="false"]`, `hasBlockingOverlay` excludes `god_mode`/`places_panel`/`map_context`, `executeAdvanceSeasonRpc` calls `onBumpRevision()` on `timeout` & `event_waiting`, `useView` does not permanently cache `domainCode: "timeout"` in `errorByKey`, `isFullScreenF1Locked` blocks live combat (`backVisible: false`) while permitting post-fight (`backVisible: true`), and `onFightEsc` uses ref-backed `tMsRef` + `playingRef.current = false` sync.

---

### Lane 2: `w22-w2-tooltip-core-wrap` (Tier 0 — `neon-high`)
- **P1s owned:** `W22-WEB-P1-05` (core architecture) + `W22-WEB-P1-06` (24 files / 69 disabled buttons).
- **Writable files (29 src + 1 test = 30 files):**
  - **Tooltip Core (5 files):**
    - `v2/apps/web/src/ui/tooltip/tooltip_chain.ts` (552 LOC)
    - `v2/apps/web/src/ui/tooltip/TooltipLayer.tsx` (507 LOC)
    - `v2/apps/web/src/ui/tooltip/tooltip_layout.ts` (233 LOC)
    - `v2/apps/web/src/ui/tooltip/use_tooltip_trigger.ts` (133 LOC)
    - `v2/apps/web/src/ui/components/WindowTooltipPortal.tsx` (410 LOC)
  - **Disabled-Button Tooltip Wraps (24 files / 69 buttons):**
    - `v2/apps/web/src/ui/hud/ObserverClockBar.tsx` (382 LOC — L210, L223, L241, L257, L312)
    - `v2/apps/web/src/ui/overlays/GameMenuMainPage.tsx` (337 LOC — L167)
    - `v2/apps/web/src/ui/shell/WindowHostFooterContext.tsx` (475 LOC — L295, L306)
    - `v2/apps/web/src/ui/shell/WindowIconRail.tsx` (576 LOC — L464, L484, L504, L524)
    - `v2/apps/web/src/ui/windows/abode/AbodeHeaderActions.tsx` (590 LOC — L149, L230, L265, L301, L436, L490, L543 — **TIGHT LOC: keep `<= 600` LOC via compact inline `<span style={{ display: "inline-flex" }} {...tip}>` or extracting static button style constants into existing `abode_helpers.ts`? Note: `abode_helpers.ts` is NOT listed above — stay inside `AbodeHeaderActions.tsx` by tightening redundant multi-line JSX props so net LOC stays `<= 598`!**)
    - `v2/apps/web/src/ui/windows/abode/AbodePlotsSection.tsx` (525 LOC — L309, L318, L328)
    - `v2/apps/web/src/ui/windows/abode/AbodeWorksSection.tsx` (484 LOC — L167, L246)
    - `v2/apps/web/src/ui/windows/beasts/BeastRosterCard.tsx` (210 LOC — L182)
    - `v2/apps/web/src/ui/windows/beasts/BeastsTab.tsx` (530 LOC — L168, L189, L234, L316, L352)
    - `v2/apps/web/src/ui/windows/beasts/InsectsTab.tsx` (549 LOC — L307)
    - `v2/apps/web/src/ui/windows/character_finder/FinderRow.tsx` (208 LOC — L174, L184, L195)
    - `v2/apps/web/src/ui/windows/provinces/ProvinceWorksTab.tsx` (522 LOC — L216, L383, L395, L407, L421, L433)
    - `v2/apps/web/src/ui/windows/refining/RefiningAlchemyTab.tsx` (298 LOC — L257)
    - `v2/apps/web/src/ui/windows/refining/RefiningItemsTab.tsx` (279 LOC — L109, L212)
    - `v2/apps/web/src/ui/windows/refining/RefiningKilnAndNamedTab.tsx` (551 LOC — L298, L502)
    - `v2/apps/web/src/ui/windows/refining/RefiningRecipesTab.tsx` (588 LOC — L369 — **TIGHT LOC: `+2` lines -> `590` LOC, safe!**)
    - `v2/apps/web/src/ui/windows/relationships/TieCard.tsx` (351 LOC — L291, L295, L299)
    - `v2/apps/web/src/ui/windows/sect/SectActionDialogs.tsx` (540 LOC — L323, L333, L343, L355, L375, L409, L419, L448, L462)
    - `v2/apps/web/src/ui/windows/sect/SectGreatList.tsx` (334 LOC — L303)
    - `v2/apps/web/src/ui/windows/sect/SectTreasuryShop.tsx` (522 LOC — L294, L374, L410, L504)
    - `v2/apps/web/src/ui/windows/sect/route.tsx` (571 LOC — L443)
    - `v2/apps/web/src/ui/windows/succession/SuccessionActionBar.tsx` (314 LOC — L222, L237, L265)
    - `v2/apps/web/src/ui/windows/tribulation/TribulationFooterBar.tsx` (98 LOC — L74)
    - `v2/apps/web/src/ui/windows/tribulation/TribulationRewardsSection.tsx` (217 LOC — L192)
  - `v2/apps/web/tests/wave22_tooltip_architecture.test.ts` *(new)*
- **Exact implementation spec:** Implement all 4 pillars from Section 3 (`closeAllRegisteredTooltipChains`, `"ttd:shell-nav"` + fixed `MutationObserver`, `activeTriggerEl.isConnected` unmount watchdog + clickable-trigger left-click auto-dismiss, smart `pointerEvents: hasInteractiveContent ? "auto" : "none"`, `avoidRects` for trigger + `[role="tablist"]`, and non-disabled `<span style={{ display: "inline-flex" }} {...tipProps}>` wrappers across all 24 listed files).
- **Regression test (`v2/apps/web/tests/wave22_tooltip_architecture.test.ts`):**
  - Verifies `closeAllRegisteredTooltipChains()` dismisses `map` + `window` + `dao_do` simultaneously.
  - Verifies `TooltipChain.click(MOUSE_BUTTON_LEFT, hit, true)` on an unlocked tooltip closes it immediately and returns `false` (never swallowing the click).
  - Verifies `TooltipLayer` sets `pointerEvents: "none"` on unlocked non-interactive tooltips (`wiki_slug: null`, 0 links) AND keeps `pointerEvents: "auto"` on locked tooltips AND unlocked interactive tooltips (`wiki_slug !== null` or `[[link]]` nodes, preserving `Open in wiki` mouse-move retention).
  - Verifies `WindowTooltipPortal` disconnects orphaned `pointerHit.source` when `activeTriggerEl.isConnected === false`.
  - AST/regex hygiene check confirming **0** remaining disabled `<button>` elements with direct tooltip spreads across all 24 owned files.

---

### Lane 3: `w22-w3-char-inv-rankings` (Tier 1 — `helium-high`)
- **P1s owned:** `W22-WEB-P1-07`, `W22-WEB-P1-08`, `W22-WEB-P1-09` + `W22-WEB-P1-06` (3 files / 3 disabled buttons).
- **Writable files (9 src + 1 test = 10 files):**
  - `v2/apps/web/src/ui/windows/character/character_styles.ts` (209 LOC)
  - `v2/apps/web/src/ui/windows/character/CharacterOverviewCongPhapCard.tsx` (374 LOC)
  - `v2/apps/web/src/ui/windows/character/CharacterCombatTab.tsx` (426 LOC — wrap disabled `btn-character-formation` at L274)
  - `v2/apps/web/src/ui/windows/character/CharacterEquipmentTab.tsx` (293 LOC — wrap disabled button at L157)
  - `v2/apps/web/src/ui/windows/inventory/inventory_helpers.ts` (582 LOC — keep `<= 598` LOC: add inline `zh` fields to existing category/slot objects = `0` net lines, plus small `localizeEquippedSlot` helper `<= 12` LOC)
  - `v2/apps/web/src/ui/windows/inventory/route.tsx` (577 LOC — pass `cat.zh` at L369 = `0` net lines)
  - `v2/apps/web/src/ui/windows/inventory/InventoryEquipmentStrip.tsx` (292 LOC — pass `slot.zh` at L150, L201, L227 + wrap disabled button at L159)
  - `v2/apps/web/src/ui/windows/inventory/InventoryDetailPane.tsx` (443 LOC — localize `item.equipped_slot` via `localizeEquippedSlot` at L89-92 & L432 so dedup works in `en`/`vi`/`zh_CN` and never leaks `Công pháp · Manual` / `功法 · Manual`)
  - `v2/apps/web/src/ui/windows/rankings/route.tsx` (517 LOC — remove `loading="lazy"` and use `decoding="sync"` at L483 + warm first 20 visible row portraits via `warmImageUrls` in `useEffect`)
  - `v2/apps/web/tests/wave22_char_inv_rankings.test.ts` *(new)*
- **Exact implementation spec:**
  1. **`W22-WEB-P1-07`:** In `character_styles.ts:154-173`, change `charCongPhapCardStyle` from `minHeight: 96, flex: 1` to `minHeight: 112, flex: "1 0 auto"`; in `CharacterOverviewCongPhapCard.tsx:252-275`, add `flexShrink: 0` and `minHeight: 16` on the manual-name / `"Empty"` `<span>` so it never compresses to `5px` while keeping `btnRect.bottom <= footerTop`.
  2. **`W22-WEB-P1-08`:** Add explicit `zh` strings to every entry in `INVENTORY_CATEGORIES` (`All`->`全部`, `Artifacts`->`法宝`, `Manuals`->`功法`, `Pills & Herbs`->`丹药灵草`, `Materials`->`材料`, `Talismans`->`符箓`, `Treasures`->`奇珍`) and `PAPERDOLL_SLOTS` (`Weapon`->`兵器`, `Armor`->`护甲`, `Ring / Jade`->`饰佩`, `Relic`->`秘宝`, `Talisman`->`符箓`, `Manual`->`功法` — explicitly NOT `"手动"`!). Pass `cat.zh` in `inventory/route.tsx:369` and `slot.zh` in `InventoryEquipmentStrip.tsx:150,201,227`. Localize `equipped_slot` in `InventoryDetailPane.tsx:89-92,432` via `localizeEquippedSlot(item.equipped_slot, lang)` before comparing with `kindLabel`.
  3. **`W22-WEB-P1-09`:** In `rankings/route.tsx:483`, remove `loading="lazy"` and set `decoding="sync"` on virtualized row portrait `<img>` tags, and call `warmImageUrls(...)` on the top 20 rendered row portrait URLs when `visibleRows` loads.
  4. **`W22-WEB-P1-06` (slice):** Wrap the 3 disabled buttons in `CharacterCombatTab.tsx:274`, `CharacterEquipmentTab.tsx:157`, and `InventoryEquipmentStrip.tsx:159` with non-disabled `<span style={{ display: "inline-flex" }} {...tipProps}>`.
- **Regression test (`v2/apps/web/tests/wave22_char_inv_rankings.test.ts`):**
  - Verifies `charCongPhapCardStyle` has `flex: "1 0 auto"` and `minHeight >= 112`.
  - Verifies every `INVENTORY_CATEGORIES` & `PAPERDOLL_SLOTS` entry defines non-empty `zh`, `Manual` slot maps to `"功法"` (and never `"手动"`), and `localizeEquippedSlot("manual", "vi" | "zh_CN")` matches `formatItemKindLabel("manual", ...)` (preventing `Công pháp · Manual` / `功法 · Manual`).
  - Verifies `rankings/route.tsx` has zero `loading="lazy"` on row portraits and warms visible portraits.
  - Verifies zero direct tooltip spreads on disabled `<button>` in the 3 owned files.

---

### Lane 4: `w22-w4-daodo-talismans` (Tier 1 — `helium-high`)
- **P1s owned:** `W22-WEB-P1-10`, `W22-WEB-P1-11`, `W22-WEB-P1-12` + `W22-WEB-P1-06` (4 files / 10 disabled buttons).
- **Writable files (8 src + 1 test = 9 files):**
  - `v2/apps/web/src/ui/windows/dao_do/dao_filters.ts` (403 LOC)
  - `v2/apps/web/src/ui/windows/dao_do/MasteryPopover.tsx` (193 LOC)
  - `v2/apps/web/src/ui/windows/talismans/route.tsx` (591 LOC — **TIGHT LOC: extract `chipStyle` into `talisman_helpers.ts` (237 LOC) to free ~12 LOC so `talismans/route.tsx` stays `<= 592` LOC even after wrapping L337 & L367 + passing owned material LT + clearing `cmdStatus` on tab switch!**)
  - `v2/apps/web/src/ui/windows/talismans/TalismanDrawCanvas.tsx` (417 LOC — includes wrapping disabled `btn-talisman-inscribe` at L392)
  - `v2/apps/web/src/ui/windows/talismans/TalismanArsenalTab.tsx` (459 LOC — wrap 4 disabled buttons at L161, L210, L250, L406)
  - `v2/apps/web/src/ui/windows/talismans/TalismanSealControlBar.tsx` (258 LOC — wrap 3 disabled buttons at L66, L85, L209)
  - `v2/apps/web/src/ui/windows/talismans/talisman_logic.ts` (159 LOC)
  - `v2/apps/web/src/ui/windows/talismans/talisman_helpers.ts` (237 LOC)
  - `v2/apps/web/tests/wave22_daodo_talismans.test.ts` *(new)*
- **Exact implementation spec:**
  1. **`W22-WEB-P1-10` (Talismans header chip `1.24:1` contrast):** Move `chipStyle` to `talisman_helpers.ts` with `backgroundColor: "var(--ttd-lacquer-header)"` (`#24150e`, un-remapped inside `.ttd-parchment-window`, ~12.5:1 contrast with `var(--ttd-gold-text)`).
  2. **`W22-WEB-P1-11` (Đạo Đồ tooltips & Mastery popover):**
     - In `dao_filters.ts:158-159, 162-163`: distinguish `health_regen_pct` (`["Health Regen /s %", "Hồi Khí Huyết /s %", "每秒气血回复%"]`) vs `health_regen_inc_pct` (`["Increased Health Regen %", "Tăng Hồi Khí Huyết %", "气血回复提升%"]`), and likewise `linh_luc_regen_pct` vs `linh_luc_regen_inc_pct`.
     - In `dao_filters.ts:324`: pass localized `areaLabel` (already computed at `L266` via `formatDaoAreaSlug(area, locale)`) instead of raw `source_key: area` (`"el:tho"`, `"el:thuy"`).
     - In `MasteryPopover.tsx:84-86, 117, 133-135, 164`: format `g.id`, `slot.group_id`, and `slot.active_mastery_id` with a clean localized/title-cased formatter (resolving option display name from `catalogs` when available, else title-casing via `humanizeSlug`), eliminating raw lowercase `"ailment curse (5)"` and raw snake_case IDs.
  3. **`W22-WEB-P1-12` (Talismans Draw material floor preview & tab-switch error clear):**
     - In `talisman_logic.ts:83-128`: extend `TalismanDrawPreviewStats` (`estimateTalismanDrawPreview` — preserving existing `inkCostLt`, `yieldMin`, `yieldMax` for `wave21_abode_craft.test.ts:145-153`!) with `requiredMatValueLt` (`V_mat_talisman = [10, 55, 300, 1600, 9000]`) and `minMatRarity` (`[1, 2, 3, 4, 4]`), plus pure helper `sumQualifyingTalismanMaterialsLt(items, minRarity)`.
     - In `talismans/route.tsx`: pass `ownedQualifyingMatLt` (computed from `paginatedInv.items`) into `TalismanDrawCanvas`, AND call `setCmdStatus(null)` on every tab switch (`1. Draw` / `2. Arsenal` / `3. Wards & Guards`).
     - In `TalismanDrawCanvas.tsx`: display `Materials Required: <owned> / <req> LT (rarity >= <min>)` alongside `Est. Ink Cost: <ink> LT`, disable `btn-talisman-inscribe` when `ownedQualifyingMatLt < requiredMatValueLt` with a clear wrapped Rosewood tooltip explaining the shortfall (`"Requires 10 LT in rarity >= 1 materials (you have 0 LT)."`).
  4. **`W22-WEB-P1-06` (slice):** Wrap all 10 disabled buttons across `TalismanArsenalTab.tsx` (4), `TalismanDrawCanvas.tsx` (1), `TalismanSealControlBar.tsx` (3), and `talismans/route.tsx` (2).
- **Regression test (`v2/apps/web/tests/wave22_daodo_talismans.test.ts`):**
  - Verifies `dao_filters.ts` distinct labels for `health_regen_pct` vs `health_regen_inc_pct` and `linh_luc_regen_pct` vs `linh_luc_regen_inc_pct`, and `buildDaoNodeTooltip` emits zero `"El Tho"` / `"El Thuy"` / `"el:"` slugs.
  - Verifies `MasteryPopover.tsx` never renders raw `g.id.replace(/_/g, " ")`.
  - Verifies `talisman_helpers.ts` / `talismans/route.tsx` chip background uses `var(--ttd-lacquer-header)` (not `var(--ttd-recess)`), `talismans/route.tsx` clears `cmdStatus` on tab change, and `estimateTalismanDrawPreview` exposes `requiredMatValueLt === 10` & `minMatRarity === 1` for T1 (`inkCostLt === 5`).
  - Verifies zero direct tooltip spreads on disabled `<button>` in the 4 Talismans files.

---

### Lane 5: `w22-w5-trade-auction-barter` (Tier 1 — `helium-high`)
- **P1s owned:** `W22-WEB-P1-13`, `W22-WEB-P1-14` + `W22-WEB-P1-06` (2 files / 3 disabled buttons).
- **Writable files (7 src + 1 test = 8 files):**
  - `v2/apps/web/src/ui/windows/auction/AuctionMetaBar.tsx` (169 LOC)
  - `v2/apps/web/src/ui/windows/auction/AuctionLiveStage.tsx` (510 LOC)
  - `v2/apps/web/src/ui/windows/barter/route.tsx` (496 LOC)
  - `v2/apps/web/src/ui/windows/barter/BarterFooterBar.tsx` (475 LOC)
  - `v2/apps/web/src/ui/windows/barter/barter_partner_panel.tsx` (378 LOC — wrap 2 disabled buttons at L193, L352)
  - `v2/apps/web/src/ui/windows/barter/barter_helpers.ts` (558 LOC)
  - `v2/apps/web/src/ui/windows/market/MarketDetailPane.tsx` (470 LOC — wrap disabled full-width `btn-market-buy-selected` at L361 using `style={{ display: "flex", width: "100%" }}`)
  - `v2/apps/web/tests/wave22_trade_auction_barter.test.ts` *(new)*
- **Exact implementation spec:**
  1. **`W22-WEB-P1-13` (Auction native `title=` removal & disabled `Claim Box` contrast):**
     - Replace all 8 native `title=` attributes in `AuctionMetaBar.tsx` (L129, L159) and `AuctionLiveStage.tsx` (L334, L351, L376, L422, L433, L459) with Rosewood `createTooltipTriggerProps` (placed on a non-disabled wrapper `<span>` for every disabled button so refusal reasons actually appear on hover!).
     - Apply `AUCTION_DISABLED_CONTROL_STYLE` (`opacity: 0.52`, already imported/defined in `auction_helpers.ts`) to disabled `btn-auction-claim-box` in `AuctionMetaBar.tsx` so it visually matches all other disabled Auction controls inside `.ttd-parchment-window`.
  2. **`W22-WEB-P1-14` (Barter Tier-1 stale error & copy accuracy):**
     - In `barter/route.tsx`: clear `cmdStatus` on every manual partner switch (`L341`, `L342`, `L347`, `L379`); when a `not_tier1` failure marks the current peer as `"tier2_only"` and triggers the auto-switch effect (`L167-172`), replace the stranded red error banner naming the old peer with a clear non-error info notice (`ok: true`) explaining `"<oldPeer> only conducts Tier-2 swaps — switched to <newPeer>."` (never stranding a red error banner belonging to peer A over peer B's panel!).
     - In `BarterFooterBar.tsx` (`BarterTier1Pane`, `L65-145`): clarify the Tier-1 offer workflow copy & subtotal label so it honestly reflects Rust `op_barter_tier1` (`world_misc_auction.rs:26-215`, which purchases Tier-1 stock from the selected partner using player LT — never mislabeling the player's own satchel rows as partner stock; label reference satchel items clearly as `"Reference item type (buys matching tier-1 stock from partner)"` or show partner-purchase clarity across `en`/`vi`/`zh_CN`).
  3. **`W22-WEB-P1-06` (slice):** Wrap disabled buttons in `barter_partner_panel.tsx` (L193, L352) and `MarketDetailPane.tsx` (L361, full-width flex wrapper so button width does not shrink).
- **Regression test (`v2/apps/web/tests/wave22_trade_auction_barter.test.ts`):**
  - Verifies **0** native HTML `title=` attributes remain in `AuctionMetaBar.tsx` and `AuctionLiveStage.tsx`.
  - Verifies `AuctionMetaBar.tsx` applies `AUCTION_DISABLED_CONTROL_STYLE` to disabled `btn-auction-claim-box`.
  - Verifies `barter/route.tsx` clears/replaces `cmdStatus` on manual and auto partner switches.
  - Verifies zero direct tooltip spreads on disabled `<button>` in `AuctionMetaBar.tsx`, `AuctionLiveStage.tsx`, `barter_partner_panel.tsx`, and `MarketDetailPane.tsx`.

---

## 5. Complete Dropped / Disproven / Deferred Audit Log (34 Items — Zero P2/P3 Creep)

### A. Strictly Rust-Owned P1s Deferred to `PLAN_W22_RUST.md` (2)
1. **`LP-01 P1-2`** — Raw `"event_waiting"` key in top-center red toast -> Rust `sim-session/src/actions/guards.rs:116` (`R22_CODE_RUST.md` P1-S3).
2. **`LP-02 P1-2`** — Raw `"breakthrough: enabled=true"` debug string in Talismans Tab 3 -> Rust `sim-session/src/actions/refining_talisman_guards.rs:545, 642-646, 694` (`R22_CODE_RUST.md` P1-S4).

### B. Disproven / Not-a-Bug Items (1)
3. **`LP-01 P2-1`** — "`Escape` does not close Inventory drawer" -> **DISPROVEN.** In `lp01/phase2b_diagnostics.json`, LP-01 hovered `Huyền Hoàng Công` right before pressing `Escape`, locking `tooltip-locked-0`; per `esc_router.ts` (`focus === "tooltip"` before `"panel"`), `Escape` correctly unwound the locked tooltip first. Confirmed disproven by `LP-06` (`run_lp06_part2.mjs:238-246`), where pressing `Escape` on Inventory without a locked tooltip closed `window-host-drawer` cleanly (`invAfterEsc: false`).

### C. All Other P2s Explicitly Dropped per Strict User Mandate (31)
- **From `R22_CODE_WEB.md` (4):** `P2-1` (duplicate `trUiText` EN-only fallbacks in non-Inventory windows), `P2-2` (`InventoryDetailPane.tsx:312` native `title=` on disabled Pawn button), `P2-3` (minor non-modal `z-index` polish), `P2-4` (minor non-blocking helper cleanup).
- **From `R22_LP01.md` (3 remaining after disproven `P2-1`):** `P2-2` (`player-portrait-name` 27px right overflow), `P2-3` (locked Inventory tooltip 3-line header wrap), `P2-4` (Character Equipment `CRAFTS` `Open ›` button width variance).
- **From `R22_LP02.md` (4):** `P2-1` (Đạo Đồ canvas edge node/label clipping), `P2-2` (Refining recipe sidebar truncation/layout), `P2-3` (Abode plot/work minor spacing), `P2-4` (Talismans draw brush minor hint polish).
- **From `R22_LP03.md` (5):** `P2-1` (open `Ward Qi` tooltip frozen while playback ticks), `P2-2` (`FormationBoard` `truong_xa` slug + truncated title), `P2-3` (`Observed Arts` pre-cast icons), `P2-4` (Fight floating-number / post-fight hint crowding), `P2-5` (`Fight Log` modal peeking over `AutopsyPanel` edges).
- **From `R22_LP04.md` (4):** `P2-1` (Economy / Market minor column/spacing), `P2-2` (Province minor badge/text), `P2-3` (Auction minor table density), `P2-4` (Barter minor visual alignment).
- **From `R22_LP05.md` (7):** `P2-01`..`P2-07` (Sect/Relationships/Quests/News/Legends/Wiki/Finder P2 cosmetic, label, and stub-tooltip polish items).
- **From `R22_LP06.md` (4):** `P2-1`..`P2-4` (Title/New Game, Settings, Game Menu, Observer/World Pulse P2 cosmetic/layout polish items).

### D. Deduplicated Raw Web P1s Folded into Canonical Entries (5)
- `LP-06 P1-3` -> folded into **`W22-WEB-P1-07`** (identical 5px `CÔNG PHÁP`/`功法` clip as `LP-01 P1-1`).
- `LP-06 P1-1` & `LP-06 P1-2` -> folded into **`W22-WEB-P1-08`** (same Inventory `zh_CN` + `equipped_slot` localization cluster as `CODE-WEB P1-3`).
- `LP-04 P1-1` & `LP-05 P1-01` -> folded into **`W22-WEB-P1-05`** (same TooltipChain / WindowTooltipPortal lifecycle & `pointerEvents` cluster as `LP-03 P1-3`).
