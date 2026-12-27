# Wave 21 Consolidation Plan — Part 1: Core Chrome, Tooltips, Icons/Artwork, Map, Đạo Đồ & Combat

- **Sources Consolidated:** `U01_THEME_TRANSITIONS.md` through `U08_COMBAT_VFX.md` (8 blind read-only UI/UX audit reports)
- **Severity Filter:** Strictly **P0, P1, and high-impact P2 ONLY** — zero P3 nitpicks, zero false positives, zero stale-capture noise
- **Oracle & Verification Contract:** Every visual/rendering fix MUST follow `.agents/rules/ui-visual-verification.md` (inspect v1 `my-game-oracle` + live `y200_prestate.json` distributions first, retain live rendered proof crops, and close on `python -I v2/tools/qa/ui_visual_fidelity_audit.py --url http://127.0.0.1:4175/ --run-probe --mode gate`)
- **Code Hygiene (All Lanes):** `<= 600` LOC per edited TS/TSX file, strict LF (`0` CR), zero `as any`, zero raw `#hex` outside `src/theme/**`, zero `three` imports in `src/ui/**`, zero breaking `sim-api` wire changes

---

## Executive Summary & Lane Counts

| Lane | Scope | P0 | P1 | P2 | Total | Rust / Wire Impact |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `w21-00-rust-ui` | Rust minimal map-metric normalization & tooltip view fixes | 1 | 3 | 1 | **5** | Rust view-only (`sim-session`), **0 `sim-api` changes** |
| `w21-01-theme-motion` | Motion tokens, tactile states, focus rings, dark disabled CSS, scrollbars, sliders, HUD chrome CSS | 0 | 4 | 5 | **9** | Web CSS/shell only |
| `w21-02-tooltips` | Unified TooltipChain coordination, outside-click dismiss, rich TooltipLayer, `useTooltipTrigger`, `MapContextMenu`, `TurnControls`, `App.tsx` | 0 | 4 | 4 | **8** | Web UI only |
| `w21-03-icons-artwork` | `/assets/*` HTTP cache + boot preload/decode warmer, `ui_live_probe.mjs` decode-wait & combat-exit fix, 731 `named_*.png` icons, `{sym:...}` inline icon pipeline & `<SpiritStoneAmount>` | 2 | 2 | 2 | **6** | Web + Vite + QA probe |
| `w21-04-map-lenses` | `trade_routes` / `tax_base` / `danger_beasts` calibration, fit-zoom terrain sharpness, Great Sect label layout/halo/collisions, `MapBottomBar` lane & legend | 1 | 5 | 2 | **8** | Web map render + HUD |
| `w21-05-dao-do` | Parallel `sheet 0` priority decode, gamma-unified silk pathways, configured/ticked tooltips + docked inspector, `220×220` minimap, camera glide, toolbar declutter | 1 | 3 | 4 | **8** | Web Dao Do render + UI |
| `w21-06-combat` | Frozen mid-stage streak + live VFX calibration, honest formations, status expiry/cleanse, honest stats/icons, honest `(Esc)` labels, log/autopsy icons, backdrop/parallax, playback polish | 1 | 6 | 5 | **12** | Web combat render + UI |
| **Part 1 Total** | **7 strictly disjoint lanes** | **6** | **27** | **23** | **56** | **0 overlapping files** |

**Is `w21-00-rust-ui` needed?** **YES (mandatory — 1 P0, 3 P1, 1 P2).** Without `host_views.rs`, the `trade_routes` `+100.0` market spike (`W21-00-01`) and `tax_base` / `danger_beasts` linear-max distortion (`W21-00-02`, `W21-00-03`) cannot be faithfully fixed in TS alone; without `views/tooltips.rs`, live inventory `item:i*` hovers fail to resolve (`W21-00-04`) and `"1 places"` / zero-pop `0 -> 0` breakdowns persist (`W21-00-05`). Part 1 touches ONLY `host_views.rs`, `views/tooltips.rs`, and `views/world_map_w13_tests.rs`, leaving all other `views/*.rs` files free for Part 2 (`w21c-windows`) additions.

### Recommended Execution Staging (Zero-Conflict Dependency Order)

1. **Stage S1 (Foundation — parallel):** `w21-00-rust-ui`, `w21-01-theme-motion`, `w21-03-icons-artwork`.
   - Locks: Rust map metrics & `item:i*` tooltip DTOs; CSS motion tokens, dark-surface `.ttd-btn:disabled`, `--range-pct` slider track CSS, and `hud_chrome.css`; `MarkupSymbolNode` AST in `l10n/markup.ts`, `<InlineSymbol>` / `<SpiritStoneAmount>`, `asset_preloader.ts`, `/assets/*` `Cache-Control`, and fixed `ui_live_probe.mjs`.
2. **Stage S2 (Core Consumers — parallel after S1):** `w21-02-tooltips`, `w21-04-map-lenses`, `w21-05-dao-do`, `w21-06-combat`.
   - `w21-02-tooltips` consumes `MarkupSymbolNode` + `<InlineSymbol>` in `TooltipLayer.tsx` and exports `useTooltipTrigger` for `w21-06` and Part 2 (`w21-07`..`w21-12`).
   - `w21-04-map-lenses` pairs directly with `w21-00-rust-ui` map metric ranges.
   - `w21-05-dao-do` & `w21-06-combat` consume `<InlineSymbol>` and the unified tooltip/trigger primitives.
3. **Stage S3 (Part 2 Windows + Wave-Closing Visual Gate):** `w21-07`..`w21-12` followed by full live visual gate.

---

## Dropped False Positives, Stale Artifacts & Non-Bugs

| Reported Item | Source | Decision & Verification Proof |
| --- | --- | --- |
| `divider_brass_filigree.png` (`276×6`, `-184px`) in `misalignedInlineIcons` | U02, U03, U04, U05 | **DROP (false positive).** Full-width horizontal separator (`MapContextMenu.tsx:442`), not an inline text icon. |
| `v2-1080p-post` stale capture screenshots (`07_inventory.png`, `17_market.png`, `20_wiki.png`, `v20_event_modal.png`) | U03-P1-03, U04-P2-07 | **DROP stale PNG artifacts; KEEP root probe fix (`W21-03-02`).** `r21` recaptures already paint inventory/market icons; real root causes are `/assets/*` caching + boot decode (`W21-03-01`) and `ui_live_probe.mjs` missing `img.decode()` wait + `Escape` opening Settings on combat exit (`W21-03-02`). |
| 6 `failedRequests` (`net::ERR_ABORTED` on `.ogg` audio streams) | U01, U04-P2-06, U05 | **DROP (non-bug).** All 5 unique `.ogg` files verified intact on disk (`478 KB–3.21 MB`); browser cancels mid-stream audio fetches during rapid scene switches. Zero image 404s. |
| `combat.escClosed: false` in `visuals_results.json` | U08 | **KEEP AS INTENTIONAL PARITY; fix misleading label (`W21-06-05`) & probe exit (`W21-03-02`).** Matches v1 `esc_router.gd:22-23` (`esc_router.ts:76` -> Settings mid-fight) and enforced by `compare_gates.py:348`. |
| Unreferenced `assets/icons/items/cong_phap_.png` stray file | U04-P2-05 | **DROP from wave code lanes (P3 hygiene).** Unreferenced on disk; zero player-visible impact. |

---

## Lane 0: `w21-00-rust-ui` (Rust Minimal Backend UI/UX Fixes)

### Writable Paths (Verified Existing on Disk)
- `v2/crates/sim-session/src/host_views.rs`
- `v2/crates/sim-session/src/views/tooltips.rs`
- `v2/crates/sim-session/src/views/world_map_w13_tests.rs`

*(Strict barrier: ZERO edits to `v2/crates/sim-api/**` and ZERO edits to `views/character*.rs`, `views/craft_abode*.rs`, `views/world_market*.rs`, or `views/world.rs`, keeping those disjoint for Part 2 handoffs.)*

### Canonical Items

#### `W21-00-01` [P0] — Remove `+100.0` market spike crushing `trade_routes` choropleth into crimson-outlined mud
- **Sources:** `U06-P0-01`
- **Root Cause:** `v2/crates/sim-session/src/host_views.rs:526-531,565-568` computes `prov.infra + prov.production_total * 0.1 + has_mkt * 100.0` and divides linearly by `max_metric`. Because `has_mkt * 100.0` inflates `max_metric`, ~85–90% of non-market provinces collapse below `0.14` (`0.39%` emerald vs v1 `42.33%`; `10.19%` crimson shortage borders vs v1 `0.10%`).
- **Exact Fix:** Inspect v1 `my-game-oracle/src/ui/greybox/map_screen.gd:_build_economy_trade_lens` and live `y200_prestate.json` province values. Compute base economic flow `prov.infra + prov.production_total * 0.1` normalized against a robust continent percentile (e.g., p90/p95 or calibrated log/sqrt curve into `0.0..0.85`), then apply a bounded market-hub uplift (`+0.15`, clamped to `1.0`) so market hubs peak in gold without crushing non-market thriving provinces below the emerald/moderate bands.

#### `W21-00-02` [P1] — Fix `tax_base` single-outlier linear compression & `"development"` alias mismatch
- **Sources:** `U06-P1-04`
- **Root Cause:** `v2/crates/sim-session/src/host_views.rs:507,567` divides `production_total` linearly by the single continent maximum, compressing ordinary developed provinces to `0.05..0.20` (`0.56%` red vs v1 `3.17%`). Separately, `normalize_map_lens` (`host_views.rs:25-26`) maps `"development"` to `"population"` while `MapBottomBar` uses `"Dev"` for `tax_base`.
- **Exact Fix:** Normalize `tax_base` using v1's percentile/p95-capped or log-scaled curve verified against `y200_prestate.json` so prosperous heartlands register across `0.35..0.95`. Align `"development"` / `"dev"` alias consistently with `tax_base` (coordinating with `W21-04-05` and updating any legacy alias assertion in `world_map_w13_tests.rs`).

#### `W21-00-03` [P1] — Fix `danger_beasts` live-world normalization inflation
- **Sources:** `U06-P1-03`
- **Root Cause:** `v2/crates/sim-session/src/host_views.rs:532-537,567` divides live `max_place_danger` by continent `max_metric` (inflating moderate danger sites into `>= 0.48` orange/crimson border warnings — `11.4×` more red/orange border pixels than v1), unlike the static fallback (`host_views.rs:609`) which normalizes against fixed `/ 10.0`.
- **Exact Fix:** Normalize live `danger_beasts` against v1's fixed absolute danger tier ceiling (`(m / 10.0).clamp(0.0, 1.0)`, verified on `y200_prestate.json` live danger distribution vs v1 `map_screen.gd:6370`) so only true tier-4+ / Beast Tide provinces hit high-danger thresholds.

#### `W21-00-04` [P1] — Resolve live `item:i*` instance IDs in `resolve_entity_tooltip`
- **Sources:** `U02-P2-03` (and live inventory hover miss in `U02`)
- **Root Cause:** `v2/crates/sim-session/src/views/tooltips.rs:88-260` strips only `prov:|place:|person:|sect:|region:` and never queries `db.items`. When `InventoryKindGrid.tsx:248` requests `item:i1`, `resolve_entity_tooltip` returns `None`, `resolve_static_tooltip` misses `"i1"` in `GameData`, and the tooltip displays `"No detailed entry registered for [[item:i1|item i1]]"`.
- **Exact Fix:** In `resolve_entity_tooltip` (`tooltips.rs:88-260`), detect `"item:"` prefix, parse live `ItemId` via `parse_prefixed_id::<ItemId>("i", raw)`, look up `db.items.get(iid)`, and return a localized `TooltipView` (item display name, kind + rarity/tier subtitle, template description/lore from `game_data` via `super::item_template_id`, wiki slug when applicable). When `raw` is not a live `i*` record, fall through cleanly to `resolve_static_tooltip` so static template keys (`item:ngung_khi_thao`, `item:blade-edge-hiding-robe`) continue resolving.

#### `W21-00-05` [P2] — Fix `"1 places"` / `"1 provinces"` pluralization & suppress redundant zero-pop breakdown
- **Sources:** `U02-P2-03`, `U05-P2-04`
- **Root Cause:** `v2/crates/sim-session/src/views/tooltips.rs:138` hardcodes `"{} holds {} places"` (`"holds 1 places"` visible in `hover_map_province.png`), line `186` hardcodes `"{prov_count} provinces"`, and lines `98-145` unconditionally attach `Breakdown("province.population")` even when `pop == 0.0` (rendering `"POPULATION 0 / = Population 0 → 0"`).
- **Exact Fix:** Singularize `"place"` vs `"places"` when `visible_places == 1` (and `"province"` vs `"provinces"` when `prov_count == 1`), and attach `tip.breakdown = if pop > 0.0 { Some(bd) } else { None }`.

### Finish Check & Regression Tests (`w21-00-rust-ui`)
- Add unit tests in `v2/crates/sim-session/src/views/world_map_w13_tests.rs` asserting:
  1. Live `y200_prestate.json` `trade_routes` metric distribution leaves `>= 40%` of provinces in `[0.30, 1.0]` and `< 15%` below `0.14` (no `+100.0` collapse).
  2. Live `tax_base` and `danger_beasts` distributions avoid single-outlier collapse and moderate-danger border flooding.
  3. `build_tooltip_detail("item:i1", ...)` resolves live `WorldDb.items` records in `en`/`vi`/`zh_CN`, while `item:ngung_khi_thao` still hits static `GameData`.
  4. `build_tooltip_detail("v1", ...)` with 1 visible place renders `"holds 1 place"` (never `"1 places"`) and returns `breakdown: None` when `population == 0.0`.
- Run: `cargo test -p sim-session --manifest-path v2/Cargo.toml world_map_w13` and `cargo clippy -p sim-session --manifest-path v2/Cargo.toml --all-targets`.

---

## Lane 1: `w21-01-theme-motion` (Global Theme, Motion, Tactile States, Focus Rings & Shared Chrome CSS)

### Writable Paths (Verified Existing on Disk)
- `v2/apps/web/src/theme/rosewood.css`
- `v2/apps/web/src/theme/kit_ornaments.css`
- `v2/apps/web/src/theme/rosewood_kit.css`
- `v2/apps/web/src/theme/panel_v1_clone.css`
- `v2/apps/web/src/ui/hud/hud_chrome.css` *(sole owner of HUD chrome CSS; zero overlap with `w21-07` TSX files)*
- `v2/apps/web/src/ui/shell/ShellWindowHosts.tsx`
- `v2/apps/web/src/ui/shell/WindowHostFooterContext.tsx`
- `v2/apps/web/src/ui/components/RosewoodModalFrame.tsx`
- `v2/apps/web/src/ui/components/CapsuleSwitch.tsx`
- `[NEW]` `v2/apps/web/tests/wave21_theme_motion.test.ts`

*(Explicitly EXCLUDED: `v2/apps/web/src/ui/shell/WindowIconRail.tsx` -> owned by `w21-07-hud-modals-obs`; `v2/apps/web/vite.config.ts` -> owned by `w21-03-icons-artwork`.)*

### Canonical Items

#### `W21-01-01` [P1] — Port v1 `ui_motion.gd` tokens & enter/exit `@keyframes` for drawers, full screens, modals, scrims & popovers
- **Sources:** `U01-P1-01`, `U05-P2-07`
- **Root Cause:** `ShellWindowHosts.tsx:387,478`, `RosewoodModalFrame.tsx:100-108,227`, and `panel_v1_clone.css:372-379` mount with zero CSS transitions or `@keyframes` (v2 has `0` UI `@keyframes`, `0/55-60` animated buttons across all 14 telemetry captures). Contrast v1 `my-game-oracle/src/ui/theme/ui_motion.gd:11-28`.
- **Exact Fix:** Define `--ttd-ease-out: cubic-bezier(0.23, 1, 0.32, 1)`, `--ttd-dur-enter: 140ms`, `--ttd-dur-exit: 100ms`, `--ttd-dur-press: 100ms`, `--ttd-dur-popover: 150ms`, `--ttd-press-scale: 0.97`, and `--ttd-settle-px: 8px` in `rosewood.css`. Add `@keyframes ttd-drawer-enter`, `ttd-fullscreen-enter`, `ttd-modal-enter`, `ttd-scrim-fade`, and `ttd-popover-enter`, wire classes on drawer/full-screen/modal/backdrop hosts, and verify `[data-reduced-motion="true"]` + `@media (prefers-reduced-motion: reduce)` (`rosewood.css:292-320`) collapse all animations and durations cleanly to `0ms`/`none`.

#### `W21-01-02` [P1] — Add tactile hover easing & `:active` press depression across all shared button, tab, rail, pill & End Turn classes
- **Sources:** `U01-P1-02`, `U05-P2-07`, `U07-P2-04`
- **Root Cause:** Only `.ttd-btn:active:not(:disabled)` (`kit_ornaments.css:264-267`) defines `:active` (instant `brightness(0.76)`, zero `transition`, zero scale), leaving `.ttd-btn-commit`, `.ttd-v1-tab`, `.ttd-tab`, `.ttd-wood-btn`, `.ttd-v1-footer-btn`, `.ttd-btn-gold`, `.ttd-v1-tile`, `.ttd-works-wing-tab`, `.ttd-chrome-btn`, `.ttd-topbar-vital`, `.ttd-topbar-icon-btn`, `.ttd-rail-btn-full`, `.ttd-rail-more-micro`, `.ttd-end-turn-btn`, `.ttd-map-pill`, and `.ttd-first-steps-item` completely static (`animatedButtons: 0/60`).
- **Exact Fix:** Add unified `transition` (`background-color`, `border-color`, `filter`, `transform` using `--ttd-dur-press` + `--ttd-ease-out`) and `:active:not(:disabled)` tactile depression (`transform: scale(var(--ttd-press-scale))` or `translateY(1px)` + subtle brightness/inset shift, with `transform: none` under reduced-motion) across all 16 classes in `kit_ornaments.css`, `panel_v1_clone.css`, `rosewood_kit.css`, and `hud_chrome.css`.

#### `W21-01-03` [P1] — Extend dual Rosewood `:focus-visible` ring to all 13+ unstyled chrome control classes & native `<select>`
- **Sources:** `U01-P1-03`, `U05-P2-07`
- **Root Cause:** `kit_ornaments.css:269-275` applies the dual `#e8d9b5` / `#1c120c` focus ring only to `.ttd-btn`, `.ttd-chrome-btn`, and `.ttd-switch-capsule`, omitting 13+ primary tabs, wood/gold/footer buttons, rail/top-bar controls, portrait dock, map pills, End Turn, First Steps items, and `<select>` (contrast v1 `rosewood_theme.gd:203..389`).
- **Exact Fix:** Apply `outline: 2px solid var(--ttd-focus-outer); outline-offset: 0; box-shadow: inset 0 0 0 2px var(--ttd-focus-inner);` to `:focus-visible` across every omitted interactive class in `kit_ornaments.css`, `panel_v1_clone.css`, `rosewood_kit.css`, and `hud_chrome.css`, plus `select:focus-visible`.

#### `W21-01-04` [P1] — Fix inverted bright-cream `#d6c59e` disabled buttons on dark rosewood chrome + add missing `:disabled` states
- **Sources:** `U02-P1-02`, `U05-P1-01`, `U07-P1-02`, `U01-P2-04`
- **Root Cause:** `kit_ornaments.css:277-288` sets global `.ttd-btn:disabled` to light parchment `#d6c59e` / `#3e2f21`, making disabled dark-chrome buttons (`MapContextMenu` `Travel here`/`Blink`, `OutlinerPanel` `+`, `DaoDoToolbar` `Apply (0)`/`Reset`) glow as the brightest items on dark rosewood (vs v1 `ROW_DISABLED_BG := #231913`). Separately, `.ttd-v1-footer-btn`, `.ttd-v1-tab`, `.ttd-tab`, `.ttd-v1-tile`, `.ttd-topbar-icon-btn`, `.ttd-rail-btn-full`, `.ttd-rail-more-micro`, and `.ttd-map-pill` lack explicit `:disabled` rules.
- **Exact Fix:** Change default `.ttd-btn:disabled` to recessed dark rosewood (`background-color: var(--ttd-lacquer-deep)`, `border: 1px solid var(--ttd-brass-line)`, `color: var(--ttd-bone-muted)`, `opacity: 0.62`, `cursor: not-allowed`), keeping `#d6c59e` / `#3e2f21` scoped strictly to `.ttd-parchment-window .ttd-btn:disabled, .ttd-parchment-disabled`. Add explicit Song-Ming `:disabled` rules to all 8 omitted classes across `panel_v1_clone.css`, `rosewood_kit.css`, and `hud_chrome.css`.

#### `W21-01-05` [P2] — Fix `.ttd-window-header` cascade clipping `.ttd-kit-header-ribbon` bottom bevel (`6px -> 2px`) & localize modal Close `aria-label`
- **Sources:** `U01-P2-01`, `U01 Cross-Slice`
- **Root Cause:** `rosewood.css:1-2` imports `rosewood_kit.css` after `kit_ornaments.css`; `.ttd-window-header` (`rosewood_kit.css:138-151`) overrides `.ttd-kit-header-ribbon`'s `border-width: 6px 22px` down to `border-bottom: 2px solid` and paints `tex_rosewood.png` behind transparent scroll-ear cutouts on every drawer and modal (`RosewoodModalFrame.tsx:112`, `WindowHostFooterContext.tsx:238`). Also `RosewoodModalFrame.tsx:170` hardcodes English `aria-label="Close"`.
- **Exact Fix:** Scope `.ttd-window-header:not(.ttd-kit-header-ribbon)` (or explicitly preserve `border-width: 6px 22px; background-color: transparent; background-image: none;` on `.ttd-window-header.ttd-kit-header-ribbon`). Localize `RosewoodModalFrame.tsx:170` `aria-label` via `uiText(lang, "Close", "Đóng", "关闭")`.

#### `W21-01-06` [P2] — Dynamic `--range-pct` brass progress fill on range sliders & cross-browser brass scrollbars
- **Sources:** `U01-P2-02`, `U01-P2-03`
- **Root Cause:** `rosewood_kit.css:440-464` paints a static gradient unrelated to slider value; `rosewood.css:367` has only a single Firefox `scrollbar-color` rule on `.ttd-parchment-window` with zero `scrollbar-width`, zero `::-webkit-scrollbar`, and zero dark-lacquer scrollbar styling (leaving clipped lists like `22_refining.png` with zero scroll affordance).
- **Exact Fix:** Update `::-webkit-slider-runnable-track` to `linear-gradient(90deg, var(--ttd-brass-bright) 0%, var(--ttd-brass-bright) var(--range-pct, 0%), var(--ttd-recess) var(--range-pct, 0%), var(--ttd-recess) 100%)` plus `::-moz-range-progress` (`background: var(--ttd-brass-bright)`). Add thin brass-on-parchment and brass-on-lacquer `scrollbar-width: thin` + `::-webkit-scrollbar*` rules on `.ttd-parchment-window`, `[data-variant="dark"]`, `.ttd-right-rail-plate`, and dark scrollable lists. *(Settings/GameMenu `--range-pct` prop binding handed off to `w21-07`.)*

#### `W21-01-07` [P2] — Remove horizontal padding on `.ttd-tooltip-link` causing detached trailing punctuation
- **Sources:** `U02-P2-03`, `U03-P2-02`
- **Root Cause:** `kit_ornaments.css:388-399` sets `.ttd-tooltip-link { padding: 0 2px; }`, visually detaching `.`, `,`, and `;` after linked Vietnamese/English proper nouns (`Thiên Tuyền Nguyên .` in `hover_map_province.png`).
- **Exact Fix:** Set `padding: 0;` on `.ttd-tooltip-link` across `kit_ornaments.css:390` (and verify hover highlight still reads cleanly on both parchment and wood surfaces).

#### `W21-01-08` [P2] — Fix `hud_chrome.css` sizing/alignment rough edges & dormant dev-strip double-offset drift
- **Sources:** `U01-P2-05`, `U03-P2-03`, `U05-P2-02`, `U05-P2-06`
- **Root Cause:**
  1. `.ttd-topbar-cartouche` (`hud_chrome.css:79-88`) `padding: 0 22px 8px 22px` shifts `season_spring.png` `-4px` vertically on 14/14 telemetry captures.
  2. `.ttd-topbar-micro-btn` (`hud_chrome.css:102-108`) shrinks Outliner/Settings to `24×24px` (`opacity: 0.82`) beside `40×40px` Wiki/Menu.
  3. `.ttd-portrait-plaque` (`hud_chrome.css:133`) hard-caps `max-width: 76px`, clipping names to `CensusM...`.
  4. `.ttd-rail-more-micro` (`height: 18px`, line `228`) & `.ttd-outliner-pin-input` (`height: 20px`, line `294`) clip `--ttd-text-xs` (`16.5px`) at `150%` `--ttd-ui-scale`.
  5. Dormant `.ttd-shell-dev, [data-dev-strip="true"]` (`rosewood.css:93-97`) duplicates `+ 32px` already added in `ShellWindowHosts.tsx:325-330`.
- **Exact Fix:** Adjust `.ttd-topbar-cartouche` padding to center content (`centerOffsetPx` within `±1px`); upgrade `.ttd-topbar-micro-btn` to cohesive `32×32px` (`opacity: 0.94`, `border-width: 1.5px`); widen `.ttd-portrait-plaque` to `min-width: 76px; width: max-content; max-width: 144px;`; change fixed `height` on `.ttd-rail-more-micro` and `.ttd-outliner-pin-input` to `min-height`; unify dev-strip offset to a single source of truth.

#### `W21-01-09` [P2] — Forward `newsUnreadCount` through `ShellWindowHosts` to `WindowIconRail`
- **Sources:** `U05-P2-03`
- **Root Cause:** `WindowIconRail.tsx:220,251,361,407` already renders `.ttd-news-unread-badge`, but `ShellWindowHosts.tsx:368-377` never accepts or forwards `newsUnreadCount`.
- **Exact Fix:** Add optional `newsUnreadCount?: number` prop to `ShellWindowHosts` and forward it to `<WindowIconRail newsUnreadCount={newsUnreadCount} ... />` (with `App.tsx` passing the live count in `w21-02-tooltips` — zero edits to `WindowIconRail.tsx`).

### Finish Check & Regression Tests (`w21-01-theme-motion`)
- Create `v2/apps/web/tests/wave21_theme_motion.test.ts` verifying:
  - Motion tokens & `@keyframes` exist in `rosewood.css` and are disabled under `[data-reduced-motion="true"]`.
  - All 16 button/tab/rail/pill/End-Turn selectors declare `transition`, `:active`, `:focus-visible`, and `:disabled`.
  - `.ttd-btn:disabled` defaults to dark rosewood while `.ttd-parchment-window .ttd-btn:disabled` stays parchment cream.
  - `.ttd-window-header.ttd-kit-header-ribbon` preserves `6px` bottom border; `.ttd-tooltip-link` has `padding: 0`; `RosewoodModalFrame` localizes Close `aria-label` in `vi`/`zh_CN`; `hud_chrome.css` uses `min-height` on scaled micro controls and `<= 600` LOC / `0` raw `#hex` outside `theme/**`.
- Run: `node --test v2/apps/web/tests/wave21_theme_motion.test.ts v2/apps/web/tests/wave20_theme_shell_contracts.test.ts`, `pnpm --dir v2 --filter web typecheck`, and live visual proof confirming `animatedButtons > 0`, unclipped header ribbons, recessed dark disabled rows, and visible Refining scrollbars.

---

## Lane 2: `w21-02-tooltips` (Unified Tooltips, Shared Trigger Hook, MapContextMenu, TurnControls & App Coordination)

### Writable Paths (Verified Existing on Disk)
- `v2/apps/web/src/ui/tooltip/TooltipLayer.tsx`
- `v2/apps/web/src/ui/tooltip/tooltip_chain.ts`
- `v2/apps/web/src/ui/tooltip/tooltip_layout.ts`
- `v2/apps/web/src/ui/tooltip/BreakdownTable.tsx`
- `v2/apps/web/src/ui/components/WindowTooltipPortal.tsx`
- `[NEW]` `v2/apps/web/src/ui/components/use_tooltip_trigger.ts` *(direct import by consumers; does NOT touch `components/index.ts`)*
- `v2/apps/web/src/ui/components/ItemCardView.tsx`
- `v2/apps/web/src/ui/overlays/MapContextMenu.tsx`
- `v2/apps/web/src/ui/overlays/map_context_actions.ts`
- `v2/apps/web/src/ui/turn/TurnControls.tsx`
- `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts`
- `v2/apps/web/src/App.tsx`
- `[NEW]` `v2/apps/web/tests/wave21_tooltips_context_menu.test.ts`

### Canonical Items

#### `W21-02-01` [P1] — Coordinate all `TooltipChain` popovers & add outside-click `mousedown` dismiss for locked map tooltips
- **Sources:** `U02-P1-05`
- **Root Cause:** Three separate `TooltipChain` instances (`App.tsx:50`, `WindowTooltipPortal.tsx:28`, `DaoDoScreen.tsx:73`) mount independent top-layer popovers without closing each other; `App.tsx` lacks a document `mousedown` outside-click dismiss handler so clicking HUD buttons fails to dismiss locked map tooltips; `use_shell_hotkeys.ts:211-265` always unwinds `winTipOpen` before `tooltipChainRef` regardless of recency.
- **Exact Fix:** Export a lightweight cross-chain coordinator (`registerTooltipChain(id, closeAllFn)`, `notifyTooltipChainActivated(id)`, `getMostRecentActiveChainId()`) from `WindowTooltipPortal.tsx` (or `tooltip_chain.ts`). Opening any chain closes competing chains first; `App.tsx` attaches capture-phase `document.addEventListener("mousedown", ...)` dismissing unlocked/locked map tooltips on outside click (matching `WindowTooltipPortal.tsx:299-342`); `use_shell_hotkeys.ts` unwinds the most recently activated open chain first.

#### `W21-02-02` [P1] — Fix `MapContextMenu` top-bar safe margin (`TOP_BAR_SAFE_Y`), `PROVINCE` tag + subtitle & disabled refusal tooltips
- **Sources:** `U02-P1-02`, `U02-P2-01`, `U02-P2-05`, `U05-P1-02`, `U02-P1-04`
- **Root Cause:** `map_context_actions.ts:327` clamps `top` to `12px`, colliding directly over `TopHudBar` (`map_context_menu.png`); `MapContextMenu.tsx:218-224` tags sect-held provinces as `COUNTRY` with no owning-sect/region subtitle; `MapContextMenu.tsx:387-396` passes `title={undefined}` on disabled `Travel here`/`Blink (Mark)` and uses 5 native HTML `title=` attributes.
- **Exact Fix:** Clamp `minTop = devMode ? 108 : 78` (matching `TOP_BAR_SAFE_Y`) with `maxHeight: calc(100vh - minTop - bottomMargin)` in `computeMapContextPosition`; label provinces `PROVINCE` with a compact `{Owning Sect} · {Region}` subtitle matching v1 `map_context_menu.gd:153-168`; replace all 5 native `title=` attributes with Rosewood `TooltipLayer` triggers that always explain why disabled `Travel here` / `Blink (Mark)` rows are unavailable. *(Dark-wood disabled button CSS lands in `W21-01-04`.)*

#### `W21-02-03` [P1] — Export shared `useTooltipTrigger` hook (hover + focus + `Q`/`F2`) & wire `ItemCardView` / `TurnControls`
- **Sources:** `U02-P1-01`, `U02-P1-04`, `U02-P2-06`
- **Root Cause:** Only 8 UI sites in v2 wire rich tooltips (vs 796 `set_tip` calls in v1), `223` native `title=` attributes fire unstyled OS boxes, and `ItemCardView.tsx:177-186` lacks focus/`Q`/`F2` keyboard tooltip opening.
- **Exact Fix:** Create `v2/apps/web/src/ui/components/use_tooltip_trigger.ts` exporting `useTooltipTrigger({ entityKey, inlineFallback, disabled })` (hover, leave, focus, blur, `Q`/`F2` immediate open via `openWindowTooltipImmediate`, always suppressing native `title`). Wire it into `ItemCardView.tsx` (making `<article>` keyboard-focusable) and replace the 3 native `title=` attributes in `TurnControls.tsx`. Part 2 lanes (`w21-07`..`w21-12`) reuse this exact hook across Character, Market, HUD, and all windows.

#### `W21-02-04` [P1] — Upgrade `TooltipLayer` visual craft: painted parchment texture, header plaque/icon/filigree, inline `{sym}` icons & `item:*` loading title
- **Sources:** `U02-P2-02`, `U02-P2-03`, `U03-P1-01`, `U03-P1-02`
- **Root Cause:** `TooltipLayer.tsx:48` sets inline `backgroundColor: "var(--ttd-parchment-base)"`, overriding `rosewood_kit.css:400` and flattening `card_tooltip.png`; `TooltipLayer` renders zero header icon plaque / filigree divider / inline link icons (`imgCount: 0` in `hover_map_province.png`) and appends raw Unicode `" ↗"` (`TooltipLayer.tsx:202`); `tooltip_layout.ts:34,71` `RAW_ENTITY_ID_RE` misses `item:i*`, flashing `"item i1"` while loading.
- **Exact Fix:**
  1. Remove `backgroundColor` from `CARD_STYLE` (`TooltipLayer.tsx:48`).
  2. Render a compact rosewood header bar with a `24×24` key-derived painted icon badge and `divider_brass_filigree.png` separator matching v1 `tooltip_layer.gd:810-960`.
  3. In `renderMarkupNodes`, handle `node.kind === "symbol"` (`MarkupSymbolNode` from `W21-03-04`) and prepend `14×14` key-derived painted icons on entity links (`<InlineSymbol>`), replacing `" ↗"` with a crisp SVG/painted wiki indicator.
  4. Extend `RAW_ENTITY_ID_RE` in `tooltip_layout.ts:34,71` to catch `item[:\s]i?\d+` / `i\d+` and show localized `"Item details"` while pending.

#### `W21-02-05` [P2] — Add diagonal safe-triangle pointer corridor for nested side-by-side tooltips
- **Sources:** `U02-P2-03`
- **Root Cause:** Sweeping diagonally from a parent link to a side-by-side child card relies solely on the fixed `0.3s` `grace` timer and can prematurely dismiss unlocked chains.
- **Exact Fix:** Track last pointer vector toward the open child card's bounding box in `tooltip_chain.ts` / `TooltipLayer.tsx` so movement inside the safe triangle preserves hover grace until arrival.

#### `W21-02-06` [P2] — Suppress duplicate `MapHoverTooltipCard` while `tooltip-card-0` is open for the same province
- **Sources:** `U02-P2-04`
- **Root Cause:** Hovering a province renders both floating `tooltip-card-0` (`App.tsx`) and bottom-right `MapHoverTooltipCard` (`TurnControls.tsx:177`) simultaneously, splitting attention.
- **Exact Fix:** Pass `hoverLabel={isMapTooltipOpenForHover ? "" : hoverLabel}` from `App.tsx` to `TurnControls` (retaining `MapHoverTooltipCard` during the `0.3s` hover delay or when tooltips are closed) and add a compact click/right-click hint footer line to province tooltips.

#### `W21-02-07` [P2] — Make `TurnControls` reminder pip an interactive button & separate from `[1×][▸]` auto-turn micro-controls
- **Sources:** `U05-P2-05`
- **Root Cause:** `TurnControls.tsx:198-266` renders `.ttd-turn-reminder-pip` as a non-clickable `<span>` crowded directly against `[1×][▸]`, looking like a speed batch indicator and ignoring clicks.
- **Exact Fix:** Convert `.ttd-turn-reminder-pip` to a `<button type="button">` with a clear Rosewood tooltip (`"N First Steps remaining"`) wired via `App.tsx` to reopen/focus `FirstStepsCard` (or advance to the next incomplete step), visually separated from `[1×][▸]` by a thin vertical brass divider. Also forward live `newsUnreadCount` from `App.tsx` to `ShellWindowHosts` (`W21-01-09`).

#### `W21-02-08` [P2] — Stop `F1` from reading `OnboardingHintBanner`'s `getting_started` slug while a side panel is open
- **Sources:** `U05-P2-08`
- **Root Cause:** `use_shell_hotkeys.ts:253-283` queries `[data-testid="onboarding-hint-banner"]`'s `data-wiki-target="getting_started"` even when `windowState.visible` is true, hijacking `F1` inside Character/Economy/Sect unlike the top-bar `[Wiki]` button (`App.tsx:419`).
- **Exact Fix:** When `s.windowState.visible` is true, resolve the active side panel's wiki slug (or `""`) instead of falling back to the map hint banner's `getting_started` attribute.

### Finish Check & Regression Tests (`w21-02-tooltips`)
- Create `v2/apps/web/tests/wave21_tooltips_context_menu.test.ts` verifying:
  - Cross-chain coordination closes competing chains when another opens; outside `mousedown` dismisses locked map tooltips; `Esc` unwinds most-recent chain.
  - `computeMapContextPosition` respects `minTop >= 78` (`108` in devMode) and never overlaps `TopHudBar`.
  - `MapContextMenu` displays `PROVINCE` + `{Sect} · {Region}` subtitle and refusal tooltips on disabled `Travel here`/`Blink (Mark)` with `0` native `title=` attributes.
  - `TooltipLayer` omits inline `backgroundColor`, renders `{sym:...}` icons, masks `item:i1` while pending, and honors safe-triangle hover grace.
  - `F1` on an open side panel does not hijack to `getting_started`; `TurnControls` reminder pip is a clickable `<button>`.
- Run: `node --test v2/apps/web/tests/wave21_tooltips_context_menu.test.ts v2/apps/web/tests/wave16_8a_settings_hotkeys.test.ts v2/apps/web/tests/wave13_8a_portals_alerts_tooltip.test.ts`, `pnpm --dir v2 --filter web test:unit`, and live capture check on `map_context_menu.png` + `hover_map_province.png`.

---

## Lane 3: `w21-03-icons-artwork` (Asset Caching/Preload, Probe Fixes, 731 Named Icons & Inline Symbol Pipeline)

### Writable Paths (Verified Existing on Disk)
- `v2/apps/web/vite.config.ts` *(SOLE owner of `vite.config.ts`)*
- `v2/apps/web/src/main.tsx`
- `v2/apps/web/src/l10n/markup.ts`
- `v2/apps/web/src/l10n/index.ts`
- `v2/apps/web/src/ui/components/asset_resolvers.ts`
- `v2/apps/web/src/ui/components/EntityLink.tsx` *(contains `EntityLink` + `RichMarkupText`)*
- `v2/apps/web/src/ui/components/index.ts`
- `[NEW]` `v2/apps/web/src/ui/components/InlineSymbol.tsx`
- `[NEW]` `v2/apps/web/src/ui/components/asset_preloader.ts`
- `v2/tools/qa/ui_live_probe.mjs`
- `[NEW]` `v2/apps/web/tests/wave21_icons_artwork_markup.test.ts`

### Canonical Items

#### `W21-03-01` [P0] — Eliminate unpainted blank dark squares on newly opened windows via `/assets/*` HTTP caching & boot icon/portrait preload warmer
- **Sources:** `U03-P0-01`, `U04-P0-01`
- **Root Cause:** `v2/apps/web/vite.config.ts:124-160` serves `/assets/*` with zero `Cache-Control` headers, triggering uncached refetches and async raster decode stalls whenever Character/Inventory/Rankings/Legends/Market/Codex open (`06_character.png` and `hover_character.png` both show 19+ blank dark squares across Thiên Phú, Vitals, Linh Căn, Công Pháp, and portrait, while HUD-shared icons paint cleanly). Zero boot preload or `img.decode()` warming exists across 596 `<img>` tags.
- **Exact Fix:**
  1. Add `Cache-Control` (`public, max-age=3600` in dev, `public, max-age=31536000, immutable` in preview) plus `Last-Modified` / conditional `304` handling for `/assets/*` in `v2/apps/web/vite.config.ts`.
  2. Create `asset_preloader.ts` (`preloadCoreUiAssets()` + `warmImageUrls(urls)`) that eagerly preloads & `img.decode()`s core Character (`tp_*`, `sym_*`, `elem_*`, `seal_way_keystoned`), Inventory, HUD, Realm frame (`frame_portrait_realm_0..4.png`), and `badge_cat_duel` PNGs in idle chunks on boot (`main.tsx`) and exports `warmImageUrls` for portrait/window prefetching.
  3. Set `decoding="sync"` on small shared UI icons (`<= 128px`) in `InlineSymbol` and `EntityLink`.

#### `W21-03-02` [P0] — Fix `v2/tools/qa/ui_live_probe.mjs` to await `img.decode()`, Dao Do 4-sheet & Wiki readiness, and clean combat exit
- **Sources:** `U03-P0-01`, `U03-P1-03`, `U04-P0-01`, `U04-P2-07`, `U07-P0-01`
- **Root Cause:**
  1. `ui_live_probe.mjs:610-631` captures screenshots after a fixed `350–450ms` wait without awaiting `img.decode()` on visible `document.images`, without waiting for `dao_do` `sheetsLoaded >= 4` (`09_dao_do.png` snapped at `sheetsLoaded: 1`), and without waiting for Wiki entries to finish loading (`20_wiki.png` snapped `"Loading live codex entries..."`).
  2. `closeActiveChrome(page)` (`ui_live_probe.mjs:576-580`) presses `Escape` after `probe.type === "fight"`, which intentionally opens Settings (`esc_router.ts:76`) instead of leaving Combat, leaving Combat + Settings stuck open for subsequent captures (`v20_event_modal.png`).
  3. `auditImages` (`ui_live_probe.mjs:121-175`) ignores `!img.complete`, allowing mid-decode blank images to pass silently.
- **Exact Fix:**
  1. Add `waitForVisibleImagesDecoded(page, 4000)` awaiting load + `img.decode()` on all visible `<img>` elements before every `page.screenshot()`.
  2. On `entry.id === "dao_do"`, wait up to `8000ms` for `window.__ttdDaoDoStats()?.sheetsLoaded >= 4` (recording cold-load duration separately). On `wiki`, wait for the loading placeholder to clear.
  3. Update `closeActiveChrome(page, entry)` so when `entry.probe?.type === "fight"`, it clicks `[data-testid="btn-fight-back-map"]` (`PlaybackBar.tsx:261`) and waits for `[data-testid="full-screen-host"][data-fullscreen-kind="fight"]` to detach cleanly before continuing.
  4. In `auditImages`, flag `!img.complete || natW === 0 || natH === 0` as `broken: true`.

#### `W21-03-03` [P1] — Unlock all 731 bespoke `assets/icons/items/named_*.png` artifact icons in `asset_resolvers.ts`
- **Sources:** `U04-P1-01`
- **Root Cause:** `asset_resolvers.ts:78-127` (`ITEM_FILE_SET`) contains `0` `named_*` entries despite `731` matching `assets/icons/items/named_*.png` files on disk (`729` hyphenated, `2` underscored: `named_nhat_nguyet_thuc_kinh.png`, `named_nhat_thuc_thien_quang_kiem.png`), and `normSlug()` (`line 29-37`) replaces `-` with `_`, breaking `729/731` filenames.
- **Exact Fix:** Add a disk-verified `NAMED_ITEM_ICON_SET` (strictly matching real files on disk — zero 404s) plus a hyphen-preserving `normNamedSlug()` helper, checked FIRST in `resolveItemIcon()` before generic fallback rules.

#### `W21-03-04` [P1] — Port v1 inline `{sym:...}` & entity-link icon pipeline into `l10n/markup.ts`, `InlineSymbol.tsx` & `EntityLink.tsx`
- **Sources:** `U03-P1-01`
- **Root Cause:** `l10n/markup.ts:1-195` supports only `text`, `link`, and `italic`; `EntityLink.tsx:107-121` (`RichMarkupText`) renders zero inline icons; 39 of 80 painted PNGs in `assets/icons/symbols/` (`dmg_force`, `dmg_physical`, `dmg_soul`, `sym_beast`, `sym_bottleneck`, `sym_chronicle`, `sym_cost`, `sym_event`, `sym_herb`, `sym_insect`, `sym_mastery`, `sym_negative_down`, `elem_hu_khong`, `elem_huyet`, etc.) are unused vs v1 `ui_symbols.gd`.
- **Exact Fix:**
  1. Add `MarkupSymbolNode { readonly kind: "symbol"; readonly id: string }` to `l10n/markup.ts` (re-exported via `l10n/index.ts`), safely parsing `{sym:id}` / `{sym_id}` with unmatched tokens preserved as plain text and zero `dangerouslySetInnerHTML`; update `flattenMarkup` and `extractMarkupLinks`.
  2. Create `InlineSymbol.tsx` exporting `resolveSymbolIcon(id, colorblind)`, `resolveEntityInlineIcon(entityKey, colorblind)`, and `<InlineSymbol>` (`14–16px` minimum size — never `<14px` muddled downscales, `vertical-align: -0.15em`, `decoding="sync"`, `white-space: nowrap` icon-word binding) backed by all 80 verified `assets/icons/symbols/*.png` assets.
  3. Update `EntityLink.tsx` (`EntityLink` + `RichMarkupText`) to render `MarkupSymbolNode` via `<InlineSymbol>` and optional `14px` prefix icons on entity links (`sect:*`, `person:*`, `prov:*`, `place:*`, `item:*`, `art:*`, `effect:*`, `realm:*`).

#### `W21-03-05` [P2] — Export unified `<SpiritStoneAmount>` & painted micro-glyph presets to retire raw Unicode & mixed `LT` currency formatting
- **Sources:** `U03-P1-02`, `U03-P2-01`
- **Root Cause:** Screens mix `[res_linh_thach.png] 31`, `[res_linh_thach.png] 0 LT`, and plain `8 LT` inside the same panels, while 72 UI lines emit raw Unicode glyphs (`☆`, `✓`, `○`, `▲`, `▼`, `✦`, `●`) instead of painted icons.
- **Exact Fix:** Export `<SpiritStoneAmount>` (consistent `[res_linh_thach.png]` icon + tabular formatted value with optional compact unit mode, never duplicating icon + redundant `LT` unintentionally) and painted micro-glyph helpers (`star_on`, `star_off`, `check_done`, `trend_up`, `trend_down` using `sym_negative_down.png`, `bullet_seal`) from `InlineSymbol.tsx` + `components/index.ts` for consumption across Part 1 (`w21-05`/`w21-06`) and Part 2 (`w21-07`..`w21-12`).

#### `W21-03-06` [P2] — Handle missing colorblind element variants (`hu_khong`, `huyet`) & align aperture fallback in `asset_resolvers.ts`
- **Sources:** `U04-P2-01`, `U04-P2-02`
- **Root Cause:** `ELEM_CB_SET` covers 11 of 13 elements (`elem_hu_khong_cb.png` and `elem_huyet_cb.png` do not exist on disk), so `resolveElementIcon()` silently falls back to standard icons under `colorblind: true`. Also `asset_resolvers.ts:52` fallback `[0.066, 0.047, 0.931, 0.948]` diverges from `portrait_resolver.ts[0]`.
- **Exact Fix:** Export `isElementColorblindFallback(element, colorblind)` (so `<InlineSymbol>` / element badges can apply a crisp high-contrast shape/ring distinction for `hu_khong` and `huyet` under colorblind mode without 404s) and align `asset_resolvers.ts:52` fallback directly to `REALM_FRAME_APERTURES[0]`.

### Finish Check & Regression Tests (`w21-03-icons-artwork`)
- Create `v2/apps/web/tests/wave21_icons_artwork_markup.test.ts` verifying:
  - Every entry in `NAMED_ITEM_ICON_SET` (731 files) and every URL returned by `resolveSymbolIcon` / `resolveEntityInlineIcon` exists on disk under `assets/` (zero 404s).
  - `resolveItemIcon("blade-edge-hiding-robe", "artifact")` and underscored `nhat_nguyet_thuc_kinh` resolve to `/assets/icons/items/named_*.png`.
  - `parseMarkup` safely parses `{sym:sym_hp}` / `{sym_qi}` alongside `[[key|shown]]` and `[i]...[/i]` with zero HTML injection.
  - `vite.config.ts` emits `Cache-Control` on `/assets/*`; `ui_live_probe.mjs` awaits `img.decode()`, `sheetsLoaded >= 4`, and clicks `btn-fight-back-map` on combat close.
- Run: `node --test v2/apps/web/tests/wave21_icons_artwork_markup.test.ts v2/apps/web/tests/v1_migrated_ui_assets_portraits_icons.test.ts`, `pnpm --dir v2 --filter web typecheck`, and live probe run confirming `06_character.png` paints all 19+ Character icons + portrait (`brokenImgs: []`) and `v20_event_modal.png` no longer captures Settings over Combat.

---

## Lane 4: `w21-04-map-lenses` (Campaign Map Sharpness, Analytical Lenses, Labels, Trade Collisions & Bottom Bar)

### Writable Paths (Verified Existing on Disk)
- `v2/apps/web/src/render/map/map_palettes.ts`
- `v2/apps/web/src/render/map/map_border_accent.ts`
- `v2/apps/web/src/render/map/map_terrain_shader.ts`
- `v2/apps/web/src/render/map/map_texture_upload.ts`
- `v2/apps/web/src/render/map/map_assets.ts`
- `v2/apps/web/src/render/map/map_paper_chunks.ts`
- `v2/apps/web/src/render/map/map_labels.ts`
- `v2/apps/web/src/render/map/map_label_layout.ts`
- `v2/apps/web/src/render/map/map_scene.ts`
- `v2/apps/web/src/render/map/map_camera.ts`
- `v2/apps/web/src/render/map/map_input.ts`
- `v2/apps/web/src/render/map/map_host.ts`
- `v2/apps/web/src/render/map/map_alive_accents.ts`
- `v2/apps/web/src/render/map/map_trade_ribbon_mesh.ts`
- `v2/apps/web/src/ui/hud/MapBottomBar.tsx`
- `v2/apps/web/src/ui/hud/MapFloatingLabels.tsx`
- `[NEW]` `v2/apps/web/tests/wave21_map_lenses_sharpness.test.ts`

### Canonical Items

#### `W21-04-01` [P0] — Calibrate `trade_routes` palette, border thresholds & full 6-swatch v1 legend
- **Sources:** `U06-P0-01`, `U06-P1-05`
- **Root Cause:** Paired with `W21-00-01`, `map_border_accent.ts:27,39-41` outlines provinces `<= 0.14` in `0.94`-alpha crimson and `map_palettes.ts:75-78` returns only 2 legend swatches (`Trade Flow`, `Trade Hub`), omitting all 4 choropleth fill tiers and shortage border key (`v1/03_map_economy_trade.png` shows `Thriving | Moderate | Struggling | Trade Flow | Trade Hub | Shortage`).
- **Exact Fix:** Calibrate `economyTradeRamp` (`map_palettes.ts:301-312`) and `TRADE_SHORTAGE_NORM` / `TRADE_PEAK_NORM` (`map_border_accent.ts:27-28`) against live `y200_prestate.json` output from `W21-00-01` to match v1's emerald-thriving realm and sparse shortage accents (`~42%` emerald, `<1%` red). Expand `getActiveLensLegendSwatches("trade_routes")` to all 6 v1 entries.

#### `W21-04-02` [P1] — Restore fit-zoom painted terrain sharpness (`tx_south_hills_no_text` `0.44×` -> `>= 0.85×` v1)
- **Sources:** `U06-P1-01`
- **Root Cause:** `map_assets.ts:18,238-254` uploads `6480×4320` `map_paper_overview.jpg`, minified `4.6×` at 1080p fit zoom through GPU box-filtered trilinear mipmaps (`map_texture_upload.ts:20-26`), dropping `tx_south_hills_no_text` edge energy from `37.52` (v1) to `16.53` (`0.440×`) and `map` sharpness ratio to `0.749`.
- **Exact Fix:** Replace blurry hardware box-mip sampling at fit zoom with crisp filtered mip generation (or high-quality downsampled overview mip levels / calibrated negative mip LOD bias + subtle contrast-preserving unsharp pass in `map_terrain_shader.ts`, keeping panning shimmer-free and preserving `untintedInHeldRegionCount === 0` and `intraRegionDoubleBorderCount === 0`). Verify sharpness ratio gain live via `ui_visual_fidelity_audit.py`.

#### `W21-04-03` [P1] — Fix Great Sect label sizing, border clamping, oracle `6–9px` halo stroke, portrait/medallion collisions & stale `131–140px` right margins
- **Sources:** `U06-P1-02`, `U06-P2-03`
- **Root Cause:**
  1. `map_labels.ts:206-211` diverges from oracle `map_view.gd:4406` (`dist * 3.0 + min(rl, rr) * 1.4`) and `map_label_layout.ts:279-315` centers symmetrically instead of clamping to `[span_min_x, span_max_x]`, shrinking `PHƯỢNG MINH CUNG` (`34px` 2-line) and letting `THIÊN XU TÔNG`'s `G` cross its east sovereign border.
  2. `map_scene.ts:487,579-586` omits `player_tile`, `abode_tile`, and `trade_routes` hub medallions from label obstacles and projects trade badges *after* label collision resolution, causing the player portrait to occlude `LẠC HÀ TÔNG` across all 4 captures and trade medallions to collide with 4 sect names on `03_map_trade_routes.png`.
  3. `MapFloatingLabels.tsx:66,94-100` uses thin `computeEngravedStrokePx` (`2.2–3.4px`) instead of oracle `computeSectHaloStrokePx` (`6–9px`, deep espresso token) and ignores `analytical` contrast polarity.
  4. `map_camera.ts:75` (`131`), `map_labels.ts:431` (`136`), `map_label_layout.ts:288` (`131`), and `map_trade_ribbon_mesh.ts:251` (`140`) retain compact-rail margins instead of `DESKTOP_RIGHT_SAFE_MARGIN_PX = 244`.
- **Exact Fix:** Restore oracle anchor weights and asymmetric span clamping; register `player_tile`, `abode_tile`, and projected trade hub medallions/pills as label obstacles BEFORE final label placement; switch `MapFloatingLabels.tsx` to `computeSectHaloStrokePx` with analytical polarity; replace all 4 stale right-margin literals with `computeRightRailClearancePx(viewportWidth)`.

#### `W21-04-04` [P1] — Tighten `danger_beasts` border thresholds, add `Rich Qi` legend swatch & relabel pinned `"War"` button to `"Danger"`
- **Sources:** `U06-P1-03`
- **Root Cause:** `map_border_accent.ts:29-30` triggers orange/crimson borders across `5.12%` of pixels (`11.4×` v1's `0.45%`); `map_palettes.ts:70-73` omits `Rich Qi` and warning orange from the legend; `MapBottomBar.tsx:261-265` mislabels `danger_beasts` as `"War"` with `badge_war_banner.png`.
- **Exact Fix:** Pair with `W21-00-03`; raise `DANGER_WARN_NORM` / `DANGER_HIGH_NORM` to match v1 scarcity (`~0.45%` border pixels); add `Rich Qi` and `Elevated Danger` legend swatches; relabel the `danger_beasts` toolbar button from `"War"` to `"Danger"` (`"Hiểm họa"` / `"险境"`) with a fitting danger/beast icon.

#### `W21-04-05` [P1] — Fix `tax_base` muddy-taupe washout & `"Dev"` alias consistency
- **Sources:** `U06-P1-04`
- **Root Cause:** `map_palettes.ts:448` damps `tax_base` alpha by `* 0.74` (vs v1 `0.85`), `map_terrain_shader.ts:375-377` double-darkens analytical land (`* vec3(0.80,0.78,0.74)` AND `mix(..., 0.549)`), and `LENS_ALIASES` (`map_palettes.ts:185`) routes `"development"` / `"dev"` to `"population"` instead of `"tax_base"`.
- **Exact Fix:** Pair with `W21-00-02`; raise `tax_base` tint alpha to `0.85`, remove double-darkening in `map_terrain_shader.ts:375-377` so analytical fills stay vibrant against the sepia veil, and align `"development"` / `"dev"` aliases with `tax_base` (matching `W21-00-02`).

#### `W21-04-06` [P1] — Fix `MapBottomBar` open-lane centering at `1280×720`, relabel `sect_realms` legend `"Terrain"` -> `"Realms"` & clean up icons/tooltips
- **Sources:** `U05-P1-04`, `U05-P2-01`, `U06-P2-01`, `U02-P1-04`
- **Root Cause:** `MapBottomBar.tsx:52` centers on raw `left: 50%`, skewing rightward toward `TurnControls` and risking collision at `1280×720`; `MapBottomBar.tsx:87,107-116` sets `LEGEND_HEADERS.sect_realms` to `"Terrain"` (`"Địa hình"`) and reuses `bubble_market.png` / `bubble_explore.png` for `Great Seat` / `Wilds & Realms`; 4 native `title=` attributes fire OS tooltips.
- **Exact Fix:** Center `MapBottomBar` inside the unobstructed bottom lane between `PlayerPortraitDock` (`112px`) and `TurnControls` (`348px`) based on `measuredVw`; change `LEGEND_HEADERS.sect_realms` to `{ en: "Realms", vi: "Cương vực", zh: "疆域" }`; match legend icons to actual map symbols; replace the 4 native `title=` attributes with `useTooltipTrigger` / `aria-label`.

#### `W21-04-07` [P2] — Gate unexplained `47.6px` pulsing yellow rings at fit zoom
- **Sources:** `U06-P2-02`
- **Root Cause:** `map_alive_accents.ts:184-185,390` draws `ringMesh` (`>= 47.6px` diameter) with zero zoom gate while incomplete Great Project sprites stay hidden below `pxPerTile >= 6.6` (`map_place_marks.ts:204`), floating unexplained empty circles over fit-zoom land.
- **Exact Fix:** Gate pulsing monument rings to match `map_place_marks.ts:204` visibility (`pxPerTile >= 6.6`) so rings only encircle visible landmark icons.

#### `W21-04-08` [P2] — Unify zoom step factors (`1.20×`) & add `reducedMotion`-safe camera focus/reset glide
- **Sources:** `U06-P2-04`
- **Root Cause:** Wheel (`1.16×`, `map_input.ts:302`), keyboard `+`/`-` (`1.25×`/`0.8×`, `map_input.ts:365-368`), and HUD buttons (`1.28×`, `map_host.ts:331-332`) zoom by three different ratios, and `focusTile` / `resetView` snap in 1 frame.
- **Exact Fix:** Standardize zoom step to `1.20×` across all 3 inputs and add a short `180ms` eased camera lerp on `focusTile` / `resetView` (instant when `reducedMotion === true`).

### Finish Check & Regression Tests (`w21-04-map-lenses`)
- Create `v2/apps/web/tests/wave21_map_lenses_sharpness.test.ts` verifying:
  - `trade_routes` has all 6 v1 legend swatches; `sect_realms` legend header is `"Realms"` (never `"Terrain"`); `danger_beasts` pinned button is `"Danger"` (never `"War"`).
  - `computeRightRailClearancePx` (`244px` desktop) is used in camera, label layout, and trade badge clamping.
  - Label obstacle list includes `player_tile`, `abode_tile`, and trade hubs; `MapFloatingLabels` uses `computeSectHaloStrokePx`.
  - Zoom step consistency (`1.20×`) and fit-zoom pulsing ring zoom gate (`pxPerTile >= 6.6`).
- Run: `node --test v2/apps/web/tests/wave21_map_lenses_sharpness.test.ts v2/apps/web/tests/wave20_map_visual_parity.test.ts`, plus mandatory live visual gate `python -I v2/tools/qa/ui_visual_fidelity_audit.py --url http://127.0.0.1:4175/ --run-probe --mode gate` confirming:
  - `untintedInHeldRegionCount === 0`, `intraRegionDoubleBorderCount === 0`, zero interior dark-ink fragmentation.
  - Live `01_map.png`–`04_map_danger.png` region crops visually verified against v1 (`tx_south_hills_no_text` crisp, `03_map_trade_routes.png` emerald thriving, zero portrait/medallion-on-label collisions).

---

## Lane 5: `w21-05-dao-do` (Đạo Đồ Load Priority, Pathways, Minimap, Tooltips/Inspector & Camera Feel)

### Writable Paths (Verified Existing on Disk)
- `v2/apps/web/src/render/dao_do/medallion_atlas.ts`
- `v2/apps/web/src/render/dao_do/edge_mesh.ts`
- `v2/apps/web/src/render/dao_do/edge_glow_mesh.ts`
- `v2/apps/web/src/render/dao_do/dao_camera.ts`
- `v2/apps/web/src/render/dao_do/dao_scene.ts`
- `v2/apps/web/src/render/dao_do/dao_labels.ts`
- `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx`
- `v2/apps/web/src/ui/windows/dao_do/dao_tooltip_helper.ts`
- `v2/apps/web/src/ui/windows/dao_do/DaoDoToolbar.tsx`
- `v2/apps/web/src/ui/windows/dao_do/DaoDoToolbarGroups.tsx`
- `v2/apps/web/src/ui/windows/dao_do/DaoDoMinimap.tsx`
- `v2/apps/web/src/ui/windows/dao_do/DaoDoOverlays.tsx`
- `v2/apps/web/src/ui/windows/dao_do/use_dao_scene.ts`
- `v2/apps/web/src/ui/windows/dao_do/dao_do.css`
- `[NEW]` `v2/apps/web/tests/wave21_dao_do_ux_parity.test.ts`

### Canonical Items

#### `W21-05-01` [P0] — Prioritize `di-sheet-0.webp` (Starts/Keystones) with parallel sheet decode & `X/4` progress indicator
- **Sources:** `U07-P0-01`
- **Root Cause:** `medallion_atlas.ts:359,413-445` sets `SHEET_LOAD_ORDER = [3, 0, 1, 2]` and decodes 4K sheets strictly sequentially, starving `sheet 0` (all 11 Starts, 58 Keystones, 342 Notables) behind `sheet 3` so players see flat brown fallback circles on Start `#69` and a blank Start Vortex (`09_dao_do.png`, `hover_dao_do.png`), while `use_dao_scene.ts:157-164` shows a static un-numbered loading toast until all 4 finish.
- **Exact Fix:** Change `SHEET_LOAD_ORDER` to `[0, 3, 1, 2]` and decode sheets with bounded 2-way concurrency (`sheet 0` + `sheet 3` first, then `1` + `2`), uploading each immediately on readiness; surface live progress (`Loading medallions X/4…`) in `DaoDoOverlays.tsx` and dismiss immediately once `sheetsLoaded === 4`.

#### `W21-05-02` [P1] — Fix pathway shader gamma mismatch, restore luminous ivory-gold trunk highlights (`7.1×` loss) & raise curve tessellation
- **Sources:** `U07-P1-01`
- **Root Cause:** `edge_mesh.ts:193` and `edge_glow_mesh.ts:172` omit `#include <colorspace_fragment>` (unlike `node_mesh.ts`/`halo_mesh.ts`), peak canvas highlights (`luma > 200`) drop `7.1×` (`1.311%` -> `0.184%`), raw Earth motif `#eedd44`/`#ff44ee` wires look neon/toy-like, and `EDGE_SEGMENTS = 10` (`edge_mesh.ts:21`) facets tight arcs.
- **Exact Fix:** Linearize sRGB color inputs and include `#include <colorspace_fragment>` in both `edge_mesh.ts` and `edge_glow_mesh.ts`; lift `isTrunk` core luminance + ivory-gold bloom to restore v1's silk-thread hierarchy; tame raw neon motif saturation slightly so nodes lead visually; increase `EDGE_SEGMENTS` from `10` to `18`.

#### `W21-05-03` [P1] — Fix `DaoDoScreen` tooltip chain (settings + `advance(dt)` clock + grace + coordinator) & add compact docked selected-node inspector
- **Sources:** `U02-P1-03`, `U07-P1-03`
- **Root Cause:** `DaoDoScreen.tsx:73,254-259` and `dao_tooltip_helper.ts:44` run a 3rd isolated `TooltipChain` with zero `.configure(settings)`, zero `setInterval` `advance(dt)` clock (`dt = 0`), and instant `closeAll()` when pointer leaves a node — breaking nested `[[effect]]` links, timer lock rings, and Settings sliders. Furthermore, selecting a node offers no docked inspector with direct `Allocate`/`Respec` actions (`hover_dao_do.png` showed `tooltips: []`).
- **Exact Fix:** Wire `tooltipChainRef.current.configure(settingsQ.data)`, register with `W21-02-01`'s cross-chain coordinator, run a `50ms` `advance(dt)` clock, and keep unlocked hover tooltips alive while `pointerLevel >= 0` (cursor over tooltip card) or within `grace`. Add a compact toggleable docked node-summary card when `selectedNodeId !== null` displaying node name, stats/trade-offs, path step count, and inline `Allocate (N) · Enter` / `Respec` buttons.

#### `W21-05-04` [P1] — Fix `.dao-minimap` `220 -> 218px` CSS-border downsample blurring 8,066 dots (`2.44×` fainter)
- **Sources:** `U07-P1-04`
- **Root Cause:** `dao_do.css:374-392` applies `border: 1.5px` inside `width: 220px; height: 220px; box-sizing: border-box;`, squeezing the `220×220` backing buffer into `218×218` CSS pixels (`live_probe.json:268-271`), dropping bright minimap dots `2.44×` (`16.07%` -> `6.58%`).
- **Exact Fix:** Set `box-sizing: content-box` on `.dao-minimap` so the canvas renders 1:1 at `220×220` CSS px (`effectiveDpr === 1.0`), raise `DOT_RGBA` alpha (`DaoDoMinimap.tsx:25`) from `0.50` to `0.68`, and apply `image-rendering: pixelated` at `dpr === 1`.

#### `W21-05-05` [P2] — Declutter Row 2 toolbar, expose all 3 primary Start roots (`Earth`/`Metal`/`Water`), add inline Back-to-Map button & kill raw `✓`
- **Sources:** `U07-P2-01`, `U03-P1-02`, `U07-P2-02`
- **Root Cause:** `DaoDoToolbar.tsx:316-390` crams 11 controls onto Row 2 (vs v1's 7) and hides `btn-dao-respec` unless an open non-start node is already selected (`line 296-306`); `DaoDoToolbarGroups.tsx:191-235` hides `Water start`, omits an inline `← Back to map` header button, and renders raw Unicode `✓` (`Earth start ✓`, `line 218`).
- **Exact Fix:** Consolidate secondary Row 2 tools into a compact cluster/popover; show all 3 primary start buttons (`Earth`, `Metal`, `Water`) directly on Row 3; replace raw `✓` with a painted `<InlineSymbol>` check/seal; keep `Respec` visibly mounted (disabled with tooltip when ineligible); add a compact `← Back to map` button in `dao-topbar`. *(Note: dark disabled styling for `Apply (0)` / `Reset` is fixed globally by `W21-01-04`; confirm `dao_do.css` has zero rule reverting it.)*

#### `W21-05-06` [P2] — Add `reducedMotion`-aware camera pan inertia & focus glide
- **Sources:** `U07-P2-02`
- **Root Cause:** `dao_camera.ts:80-115` jumps instantaneously on drag release, zoom, `"Whole tree"`, `"My marks"`, minimap clicks, and search `<`/`>` stepping.
- **Exact Fix:** Add damped pan inertia and `180–240ms` target lerp in `DaoCamera` / `DaoDoScene` (strictly bypassed — instant jump — whenever `reducedMotion === true` so `live_probe.mjs --reduced-motion` stays frozen).

#### `W21-05-07` [P2] — Fix overlapping bottom-left status & loading toast coordinates + reduced-motion checkbox guard
- **Sources:** `U07-P2-03`
- **Root Cause:** `dao_do.css:424` (`.dao-status-bar`) and `:539` (`.dao-loading-overlay`) share identical `left: 16px; bottom: 58px` coordinates and stack over each other during loading; `dao_do.css:524` lacks a `prefers-reduced-motion` / `[data-reduced-motion="true"]` guard on the checkbox toggle transition.
- **Exact Fix:** Wrap `.dao-loading-overlay` and `.dao-status-bar` in a bottom-left flex column (`gap: 6px`) above `.dao-zoom-pill` and add `@media (prefers-reduced-motion: reduce), [data-reduced-motion="true"]` transition disable on `.dao-pill-toggle`.

#### `W21-05-08` [P2] — Show subtle zoomed-in Keystone/region landmark labels (`<= 12`) when browsing main Đạo Đồ
- **Sources:** `U07-P2-04`
- **Root Cause:** `dao_labels.ts:75-79` returns `[]` on the main graph whenever no search/hover/selection is active, leaving opening zoom (`scale = 41.54`) without landmark orientation.
- **Exact Fix:** Project up to `12` low-opacity visible Keystone/cluster landmark names when zoomed in (`scale >= 22`), automatically yielding to search/hover/selection labels.

### Finish Check & Regression Tests (`w21-05-dao-do`)
- Create `v2/apps/web/tests/wave21_dao_do_ux_parity.test.ts` verifying:
  - `SHEET_LOAD_ORDER[0] === 0` and concurrent decode progress callback fires `1..4`.
  - `edge_mesh.ts` and `edge_glow_mesh.ts` contain `#include <colorspace_fragment>` and `EDGE_SEGMENTS >= 16`.
  - `DaoDoScreen` configures its `TooltipChain` from `SettingsView`, advances `dt > 0`, and preserves open hover tooltips while cursor is on card.
  - `.dao-minimap` uses `box-sizing: content-box` (`cssW === bufW === 220`); zero raw `✓` in `DaoDoToolbarGroups`; camera glide is instant under `reducedMotion`.
- Run: `node --test v2/apps/web/tests/wave21_dao_do_ux_parity.test.ts v2/apps/web/tests/wave20_dao_do_animation_parity.test.ts`, plus live visual gate verifying `daoDoAnimation.renderCountDelta > 0`, `identicalFrames === false`, `frozenWheel === false` (`reducedMotion`: frozen), `sheetsLoaded === 4`, `09_dao_do.png` sharpness ratio recovery (`>= 0.85`), and crisp `220×220` minimap.

---

## Lane 6: `w21-06-combat` (Fight Arena VFX, Formation Integrity, Live Status/Stats, Log/Autopsy Icons & Playback UX)

### Writable Paths (Verified Existing on Disk)
- `v2/apps/web/src/render/fight/fight_scene.ts`
- `v2/apps/web/src/render/fight/fight_scene_stage.ts`
- `v2/apps/web/src/render/fight/fight_scene_layers.ts`
- `v2/apps/web/src/render/fight/fight_stage_layout.ts`
- `v2/apps/web/src/render/fight/vfx_timeline_scan.ts`
- `v2/apps/web/src/render/fight/shaders/backdrop_and_ui.ts`
- `v2/apps/web/src/render/fight/shaders/index.ts`
- `v2/apps/web/src/render/fight/shaders/fields.ts`
- `v2/apps/web/src/ui/windows/fight/FightScreen.tsx`
- `v2/apps/web/src/ui/windows/fight/FightDuelHeader.tsx`
- `v2/apps/web/src/ui/windows/fight/FightVitalsHeader.tsx`
- `v2/apps/web/src/ui/windows/fight/FightTrayGrid.tsx`
- `v2/apps/web/src/ui/windows/fight/FightLogDrawer.tsx`
- `v2/apps/web/src/ui/windows/fight/AutopsyPanel.tsx`
- `v2/apps/web/src/ui/windows/fight/AutopsyMetricGrid.tsx`
- `v2/apps/web/src/ui/windows/fight/MiniFormationBoard.tsx`
- `v2/apps/web/src/ui/windows/fight/FormationBoard.tsx`
- `v2/apps/web/src/ui/windows/fight/formation_board_helpers.ts`
- `v2/apps/web/src/ui/windows/fight/PlaybackBar.tsx`
- `v2/apps/web/src/ui/windows/fight/use_fight_playback.ts`
- `v2/apps/web/src/ui/windows/fight/fight_dashboard_data.ts`
- `v2/apps/web/src/ui/windows/fight/fight_formation_data.ts`
- `v2/apps/web/src/ui/windows/fight/fight_screen_helpers.ts`
- `v2/apps/web/src/ui/windows/fight/fight_l10n.ts`
- `v2/apps/web/src/ui/windows/fight/fight.css`
- `[NEW]` `v2/apps/web/tests/wave21_combat_vfx_ux.test.ts`

*(Hard safety invariant: NEVER weaken `flash_safety.ts` or `render/fx/fx_flash_limiter.ts` — the `<= 3 flash/s` wall-clock cap, `divine_ripple <= 2/s`, `>= 500ms` gap, and Calm/reduced-motion guards are non-negotiable.)*

### Canonical Items

#### `W21-06-01` [P0] — Eliminate static mid-stage cream blur streak (`x=747..828, y=308..330`) & restore readable center-stage combat VFX choreography
- **Sources:** `U08-P0-1`
- **Root Cause:** Across three independent captures (`0.2s`, `1.1s`, `5.8s`), an identical frozen pale-cream streak sits at `x=747..828, y=308..330` (`1,306 px > 120 lum`, `max diff = 0`, absent from `1008.webp`), while center-stage VFX barely register (`p99 ≈ 55` lum, only `0.3%` pixel delta between active crit `1.1s` and `5.8s`). `shaders/index.ts:152-153,300` and `shaders/fields.ts:192,408` premultiply `rgb * finalA` before outputting `alpha = finalA` under `THREE.AdditiveBlending` (double-attenuating additive intensity to `finalA²`).
- **Exact Fix:** Inspect live Three.js scene meshes/textures at `t = 200 / 1100 / 5800 ms` to locate and remove the mesh/uniform/alpha leak producing the frozen streak; calibrate additive shader output (`rgb` vs `alpha` premultiply under `AdditiveBlending`) and active beat scale/opacity against live v1 combat recordings so `daoArray`, `bladeArc`, `qiBeam`, `ward`, `bloom`, and `flipbook` read vividly on hit/crit/ward beats while strictly honoring the `<= 3 flash/s` limiter. Retain live mid-cast, mid-impact, and ward-shatter proof crops in `production/qa/evidence/`.

#### `W21-06-02` [P1] — Stop fabricating enemy formation (`"Three Flowers at the Crown"`) & fix Side A truncation/socket states
- **Sources:** `U08-P1-1`
- **Root Cause:** `fight_formation_data.ts:62-96,164,170-171` hardcodes every enemy with `>= 1` observed art as `"Three Flowers at the Crown"`, `fillPct: 100`, fake 3-node `+` crown + locked `L2` hub, and `+0% · ×1.00`; Side A truncates past 4 slots (`slice(0, 4)`), pads fake locked `L2..L4` nodes, invents client-side `synergyBonus`, and `MiniFormationBoard.tsx:222-254` draws unlocked-empty and locked sockets identically (displaying `laid 50%` over 1 filled + 3 locked `L2..L4` nodes).
- **Exact Fix:** Render Side B strictly from observed `log_rows` arts under an honest `"Observed Arts"` label with zero fabricated formation name, crown topology, hub, polarities, or `laid 100%`; render Side A's real slot count without truncating/padding fake locked nodes; visually separate unlocked-empty vs locked slots and derive fill % and power strictly from `FormationBoardView`.

#### `W21-06-03` [P1] — Expire & cleanse bottom-tray buffs/debuffs/wards and deduplicate the `STATUS` strip
- **Sources:** `U08-P1-2`
- **Root Cause:** `fight_dashboard_data.ts:346-375` inserts statuses into `buffsMap`/`debuffsMap` without ever pruning expired `row.values[1]` (`untilMs`), never removes cleansed statuses on `row.kind === "cleanse"` (instead adding `"cleanse"` as a buff chip!), never expires ended wards, and builds `statusStrip` (`line 375`) as a literal copy of `wards`/`buffs`/`debuffs`.
- **Exact Fix:** Mirror `vfx_timeline_scan.ts:207-230` expiration (`untilMs`) and `cleanse` pruning inside `computeFighterTraySummary`, expire ended wards cleanly, remove `"cleanse"` from `buffsMap`, and dedicate `statusStrip` to distinct battle states (stance, Qi exhaustion, fatigue, `pb_windup` channel matching v1 `fight_chip.gd:46-47`).

#### `W21-06-04` [P1] — Fix misleading live `ATK`/`DEF`/`Crit`/`Ward` stat plates, wire unused `SYM_WARD/DODGE/CRIT` icons & boost dark-on-dark contrast
- **Sources:** `U08-P1-3`, `U03-P2-04`
- **Root Cause:** `fight_dashboard_data.ts:378-383` puts cumulative damage dealt/mitigated behind `SYM_ATK_ICON`/`SYM_DEF_ICON` (`FightVitalsHeader.tsx:148-151`, zero tooltips), labels realized crit rate `Crit` (swinging `0% -> 100% -> 33%`), labels cumulative ward Qi spent `Ward`, and `FightTrayGrid.tsx:159-160` reuses `status_shield.png` for both `Ward` and `Block` while leaving `SYM_WARD_ICON`, `SYM_DODGE_ICON`, and `SYM_CRIT_ICON` (`fight_dashboard_data.ts:41-43`) unused. Tiny metallic icons also blend into dark lacquer chrome.
- **Exact Fix:** Display real fighter stats when available or relabel running counters transparently with Rosewood hover tooltips (`"Dealt so far"`, `"Mitigated"`, `"Realized crits (c/h)"`, `"Ward Qi spent"`), wire `SYM_WARD_ICON`, `SYM_DODGE_ICON`, and `SYM_CRIT_ICON` for distinct `Ward`/`Block`/`Evade`/`Crit` iconography, and raise icon legibility against dark chrome via subtle bright-brass sockets or contrast framing in `fight.css`.

#### `W21-06-05` [P1] — Fix misleading `"Back to Map (Esc)"` labels & unify post-fight `Skip to result` / natural-end `Esc` exit
- **Sources:** `U08-P1-4`
- **Root Cause:** Mid-fight `Esc` intentionally opens Settings (`esc_router.ts:76`, `compare_gates.py:348`), yet `PlaybackBar.tsx:262` unconditionally prints `"Back to Map (Esc)"` while `!isEnded`. Additionally, `AutopsyPanel.tsx:363` says `"Back to Map (Esc)"`, but when opened via `Skip to result` (`FightScreen.tsx:287`), the first `Esc` only closes Autopsy (`use_fight_playback.ts:229`), requiring two `Esc` presses unlike natural fight end (`FightScreen.tsx:191`).
- **Exact Fix:** Display `"Back to Map"` (omitting `(Esc)`) whenever `!isEnded || logOpen || tab === "formation"`, showing `(Esc)` strictly when one `Esc` exits to the map, and unify `Skip to result` vs natural-end `Esc` handling cleanly without breaking `compare_gates.py:348`'s mid-fight `escClosed === false` invariant.

#### `W21-06-06` [P1] — Add inline icons to `FightLogDrawer` & `AutopsyPanel` and fix Bullet 1's wrong fallback element icon
- **Sources:** `U08-P1-5`, `U03-P1-01`
- **Root Cause:** `FightLogDrawer.tsx:212-254` renders 0 inline icons (vs v1 `fight_log_view.gd:94-156`'s `14×14` `EventIcon`); `AutopsyPanel.tsx:210-222,266-296` and `AutopsyMetricGrid.tsx:118-167` omit `artIconUrl()` thumbnails on Bullet 2 and `Missed Casts`; `fight_dashboard_data.ts:549-550` checks `ELEMENT_SYMBOL_MAP` *after* localizing `topKind` (`"Untyped"`, `"Soul"`, `"Vô hệ"`, `"Phù Bảo"`), silently falling back to `foeLook.element || "metal"` and pairing non-elemental text with the wrong element icon.
- **Exact Fix:** Keep canonical unlocalized channel slug alongside `topKindLabel` (mapping untyped/soul/physical/triggered to `dmg_physical` / `dmg_soul` / `dmg_force` via `<InlineSymbol>`); add `14×14` inline event/element/art icons to every `FightLogDrawer` row; add `16×16` `artIconUrl()` thumbnails to `AutopsyPanel` Bullet 2, `Missed-Cast Jump`, and Tab 2 `Missed Casts`.

#### `W21-06-07` [P1] — Lift over-crushed `1536×864` backdrop exposure, pass real `placeContinentId` & fix `z = 0.25` portrait parallax margin collapse
- **Sources:** `U08-P1-6`
- **Root Cause:** `fight_scene.ts:519-520` crushes backdrop exposure (`uExposure = 0.38`, `uDesaturate = 0.35`, `lum 22.0` vs v1 `33.9`); `fight_scene.ts:501` omits `placeContinentId` when calling `resolveArenaBackdropSpec`; `fight_scene.ts:187-188` places portraits at `z = 0.25` while `fight_stage_layout.ts:87-91` calculates `flankOffsetX` at `z = 0`, pushing portraits outward so outer margins shrink from v1's `~46px` to `~9–10px`.
- **Exact Fix:** Pass real `placeContinentId` from fight metadata into `resolveArenaBackdropSpec`; lift `uExposure` to `~0.58–0.62`, lower `uDesaturate` to `~0.16`, and bias `backdrop_and_ui.ts:127-139` vertical crop slightly toward the upper horizon; compensate `z = 0.25` perspective scaling inside `computeFightStageLayout` so outer portrait margins restore v1's `~40–46px`.

#### `W21-06-08` [P2] — Re-anchor floating damage numbers, widen horizontal stagger & localize all 5 English callouts
- **Sources:** `U08-P2-1`
- **Root Cause:** `fight_screen_helpers.ts:40` clamps popups against the stage ceiling (`y=196..227`), `vfx_timeline_scan.ts:266` horizontal jitter spans only `~8px`, and `vfx_timeline_scan.ts:288-299` hardcodes English `"KO!"`, `"LAST STAND!"`, `"REFUSED!"`, `"EVADE"`, `"WARD"`.
- **Exact Fix:** Project popups relative to portrait corners with wider horizontal lane staggering and punchier non-crit stroke/scale, and localize all 5 callouts via `trFight()` in `fight_l10n.ts`.

#### `W21-06-09` [P2] — Upgrade tray chip & formation-node tooltips to Rosewood `useTooltipTrigger` & make scrub ticks interactive
- **Sources:** `U08-P2-2`, `U02-P1-04`
- **Root Cause:** `FightTrayGrid.tsx:87` uses 6 bare native `title=` attributes (no stacks/duration/focus), `MiniFormationBoard.tsx:93,140,155` hides nodes inside `<svg aria-hidden="true">` with zero tooltips, and `PlaybackBar.tsx:216-229` (`fight.css:388`) sets `pointer-events: none` on turning-point scrub markers.
- **Exact Fix:** Wire `useTooltipTrigger` (hover + focus + `Q`/`F2`) with duration/stack/trigger details onto `FightTrayGrid` chips and `MiniFormationBoard` nodes (removing native `title=`), and make scrub markers hoverable (timestamp + event summary) and clickable to seek.

#### `W21-06-10` [P2] — Rename `"Diagram: On"` -> `"Edit Formation"` & localize raw snake_case slugs in `FormationBoard`
- **Sources:** `U08-P2-3`, `U03-P1-02`
- **Root Cause:** `FightDuelHeader.tsx:93` labels the full-screen Formation editor toggle `"Diagram: On"`, while `FormationBoard.tsx:217-250,326,370-420` & `formation_board_helpers.ts:12-30` display raw English snake_case slugs (`hp_le_50`, `foe_hp_le_35`, `cleanse_any`, `foreseen`, `ambush`) and raw `◈`/`◇` glyphs (`FormationBoard.tsx:246`).
- **Exact Fix:** Rename button to `"Edit Formation"` (`"Sửa Trận Pháp"` / `"编辑阵法"`), map all preset/lay/condition/guard slugs through `trFight()` localized human labels, and replace raw `◈`/`◇` with painted/CSS indicators.

#### `W21-06-11` [P2] — Render concurrent Ward + Body shield bars, add reserved-Qi hatch & HP contrast scrim
- **Sources:** `U08-P2-4`
- **Root Cause:** `FightVitalsHeader.tsx:106-112` hides `Body shield` completely whenever `Ward shield` is active; `SubBar` (`line 55-76`) omits v1's hatched `reserved` Qi share (`fight_stat_bar.gd:13-15,55`); `HealthBar` lacks a dark contrast scrim behind bright crimson fills.
- **Exact Fix:** Render both shield segments when concurrently active, render hatched reserved-Qi overlay on the Qi `SubBar`, and add a subtle translucent dark text scrim inside `HealthBar`.

#### `W21-06-12` [P2] — Add `↺` Restart button, fix 720p `PlaybackBar` overflow & clean up `AutopsyPanel` Tab 1 / raw Unicode
- **Sources:** `U08-P2-5`, `U08-P2-6`, `U03-P1-02`
- **Root Cause:** `PlaybackBar.tsx:128-293` has no Restart (`0.0s`) button (unhinted `R` only works post-fight), uses raw `●` (`line 240`) and `✓` (`line 270`), and overflows `1280×720` in Vietnamese (`fight.css:52` `overflow: hidden`); `AutopsyPanel.tsx:237-247` embeds a full `BreakdownTable` inside cramped Tab 1 (`~417px` @1080p / `~296px` @720p) and lacks `data-testid` on the `×` close button (`line 157-166`).
- **Exact Fix:** Add compact `↺` Restart (`0.0s`) button (plus `(R)` hint post-fight), replace raw `●` / `✓` with painted `<InlineSymbol>` icons, compact secondary `Calm`/`SFX` toggles so `PlaybackBar` fits comfortably under `1,200px` in `en`/`vi`/`zh_CN`, move `BreakdownTable` exclusively to Tab 2 (matching v1 `26_combat.png`), and add `data-testid="btn-autopsy-close"`.

### Finish Check & Regression Tests (`w21-06-combat`)
- Create `v2/apps/web/tests/wave21_combat_vfx_ux.test.ts` verifying:
  - `buildMiniFormationPreview` for Side B never returns `"Three Flowers at the Crown"` or fake crown hubs; Side A never pads fake locked slots beyond real board size.
  - `computeFighterTraySummary` expires statuses past `untilMs`, removes cleansed debuffs on `row.kind === "cleanse"`, never adds `"cleanse"` as a buff, and does not duplicate `wards`/`buffs`/`debuffs` in `statusStrip`.
  - `PlaybackBar` omits `(Esc)` while `!isEnded`; `esc_router` mid-fight `Esc -> "settings"` invariant remains intact (`compare_gates.py:348`).
  - `FightLogDrawer` renders inline icons; `AutopsyPanel` Bullet 1 does not fall back to `foeLook.element` on untyped/soul/localized channels; `btn-autopsy-close` exists; `FormationBoard` emits zero raw `hp_le_50` slugs.
  - `computeFightStageLayout` compensates `z = 0.25` perspective; `flash_safety` `<= 3 flash/s` tests stay 100% green.
- Run: `node --test v2/apps/web/tests/wave21_combat_vfx_ux.test.ts v2/apps/web/tests/wave20_fight_visual_parity.test.ts v2/apps/web/tests/wave13_7b_fight_safety.test.ts`, plus live rendered proof frames (`t = 200ms`, active crit/cast beat, ward shatter, and post-fight autopsy) confirming zero frozen streak at `x=747..828, y=308..330`, vivid center-stage VFX, `~40px` outer portrait margins, and `0` console/WebGL errors.

---

## Handoffs to Part 2 Lanes (Zero File Collision)

### Handoff to `w21-07-hud-modals-obs` (From U01–U05)
*(Note: `w21-01-theme-motion` is the SOLE owner of `v2/apps/web/src/ui/hud/hud_chrome.css` and already fixes `.ttd-topbar-cartouche` `-4px` offset, `.ttd-topbar-micro-btn` `32×32px` sizing, `.ttd-portrait-plaque` overhang, scaled `min-height` controls, HUD transitions, and `:focus-visible` rings there.)*

1. **`v2/apps/web/src/ui/shell/WindowIconRail.tsx`** (`U05-P1-05`, `U05-P1-03`, `U05-P2-08`, `U02-P1-04`):
   - Fix duplicate `"F"` hotkey in `MORE_RAIL_ITEMS` (`line 71` `character_finder` -> `"Ctrl+F"` in Mortal mode vs `line 77` `refining` `"F"`).
   - Auto-switch to compact 2-column rail when viewport height `< 980px` (`line 295`) so `1600×900` laptops never clip `FirstStepsCard` / `OutlinerPanel`.
   - Add outside-pointerdown dismiss on `rail-more-drawer` and cleanly separate lifecycle preview routes (`Fight`/`Tribulation`/`Succession`, `line 78-80`); replace 4 native `title=` attributes with `useTooltipTrigger`.
2. **`v2/apps/web/src/ui/hud/RightRailStack.tsx`** (`U05-P1-03`):
   - Coordinate height budget with compact rail at `1280×720` and `1600×900` so `FirstStepsCard` and `OutlinerPanel` remain unobstructed.
3. **`v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx:560` / `OnboardingHintBanner.tsx`** (`U05-P1-04`):
   - Center `OnboardingHintBanner` inside the unobstructed bottom lane (`112px`..`vw - 348px`) instead of raw `left: 50%` so it never overlaps `TurnControls` at `1280×720`.
4. **`v2/apps/web/src/ui/outliner/FirstStepsCard.tsx:241` & `OutlinerPanel.tsx`** (`U03-P1-02`, `U02-P1-04`):
   - Replace raw Unicode `"✓"` / `"○"` in `FirstStepsCard.tsx:241` with painted `<InlineSymbol>` icons. *(Outliner `+` disabled dark styling is already fixed in `W21-01-04`.)*
5. **`v2/apps/web/src/ui/hud/TopHudBar.tsx`** (`U02-P1-04`, `U03-P1-02`):
   - Replace raw `"▲"` delta arrow (`line 282`) with painted `<InlineSymbol>` and replace 8 native `title=` attributes with `useTooltipTrigger` (`W21-02-03`). Also replace native `title=` on `ObserverClockBar.tsx` (`7`), `AlertRow.tsx` (`3`), `PlayerPortraitDock.tsx` (`3`), and `MusicPlayerWidget.tsx` (`3`).
6. **`v2/apps/web/src/ui/settings/**` & `v2/apps/web/src/ui/overlays/{GameMenuAudioStrip,TitleNewGameModal,TitleLandingPage,GameMenuOverlay,GodModeDrawer,ObserverJournalOverlay}.tsx`** (`U01-P2-02`, `U03-P1-02`, `U04-P2-04`):
   - Bind inline `style={{ "--range-pct": `${pct}%` }}` on all `<input type="range">` controls so `W21-01-06`'s dynamic brass track fills to the thumb.
   - Replace 7+ raw Unicode `"✓"` prefixes in `TitleNewGameModal.tsx` / `TitleLandingPage.tsx` with painted `<InlineSymbol>` icons.
   - Add explicit `objectPosition` on `objectFit: "cover"` plates (`TitleNewGameModal.tsx:211`, `GameMenuOverlay.tsx:406`, `ObserverWorldPulseDock.tsx:147`, `GodModeDrawer.tsx:264`, `ObserverJournalOverlay.tsx:167`).

### Brief Cross-Slice Handoff to `w21-08`..`w21-12` (U02 / U03 / U04 Window-Local Items)
- **`w21-08-char-inv-beasts`:** Wire `useTooltipTrigger` on Character Thiên Phú / Vitals / Linh Căn / Traits / Công Pháp (`U02-P1-01`) and remove raw ID leaks `title={data.person_id}` (`CharacterBiographyTab.tsx:106`, `character/route.tsx:199`, `U02-P1-04`); add `inlineFallback` + `useTooltipTrigger` (`Q`/`F2`) on `InventoryKindGrid.tsx:248` (`U02-P2-03/P2-06`); evaluate `128×192` portrait thumb tier + tighten `REALM_FRAME_APERTURES` in `portrait_resolver.ts` (`U04-P1-02/P2-02`); restore dark brass KPI sockets in Beasts (`U04-P2-05`) and `<SpiritStoneAmount>` in `InsectsTab.tsx` (`U03-P2-01`).
- **`w21-09-abode-craft`:** Adjust Abode hero height / biome `objectPosition` (`abode.css:14-29`, `AbodeHeroSection.tsx:55`, `AbodeWorksSection.tsx:265`, `U04-P1-03/P2-04`); adopt `<SpiritStoneAmount>` and replace raw `✦` (`RefiningItemsTab.tsx:97`, `U03-P1-02/P2-01`).
- **`w21-10-sect-market-barter`:** Wire `useTooltipTrigger` on Market list rows & `(Breakdown)` (`U02-P1-01`); adopt `<SpiritStoneAmount>` and painted trend icons in `MarketDetailPane.tsx` / `market_helpers.ts` / `barter_partner_panel.tsx`, brighten dark-on-dark Barter tab icons (`U03-P1-02/P2-01/P2-04`); add `objectPosition` on `SectGreatList.tsx:181` (`U04-P2-04`).
- **`w21-11-econ-auction-wiki`:** Replace raw `"☆"` (`AuctionLotsManifest.tsx:230`) and `"✦"` (`AuctionLiveBanner.tsx:53`, `AuctionMetaBar.tsx:113`) with painted `<InlineSymbol>` icons (`U03-P1-02`).
- **`w21-12-world-endgame`:** Fix `tribulation_storm.png` upscale & dim muted subtitle contrast (`TribulationHeroBanner.tsx:68-80,122,182`, `U04-P1-03/P2-03`); fix `observer_chronicle_header.png` `1162×72` slit crop (`world_legends/route.tsx:276-295`, `U04-P1-03`); fix `TieCard.tsx:196` `objectFit: "fill"` -> `"contain"` & wire `useTooltipTrigger` (`U04-P2-02`, `U02-P2-06`); wrap `SuccessionHeirGrid.tsx:203-218` in `realmApertureInsetStyle` (`U04-P2-02`); diversify `NewsRowCard.tsx:49,109` category icons (stop repeating `seal_jade.png`) + wire `useTooltipTrigger` (`U03-P2-04`, `U02-P2-06`); retire raw Unicode glyphs (`ProvinceLedgerPanel.tsx`, `rankings/route.tsx`), `<SpiritStoneAmount>` (`ProvinceWorksTab.tsx`), raise `11–12px` icons to `>= 14px` (`QuestCards.tsx`, `NewsRowCard.tsx`), and add explicit `objectPosition` on `Province*Tab`, `WorldLegendsTabs`, and `CodexTabs` (`U04-P2-04`).
