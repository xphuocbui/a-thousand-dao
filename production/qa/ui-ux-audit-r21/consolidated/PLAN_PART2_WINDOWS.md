# Wave 21 Stage S0 — Consolidated Implementation Plan (Part 2: HUD, Modals, Observer & All Gameplay Windows)

- **Scope:** Consolidation of `U05_HUD_SHELL_RAIL.md` (HUD/rail/outliner items only) and `U09_CHARACTER.md` through `U16_MODALS_OBSERVER_UX.md` (all 8 window/modal/observer audit reports), fully reconciled against `PLAN_PART1_CORE.md` (#954).
- **Filter Policy:** **P0, P1, and high-impact P2 ONLY — ZERO P3s, ZERO false positives.**
- **Execution Stage:** **Stage S3** (after Part 1 **S1** `w21-00`/`w21-01`/`w21-03` and **S2** `w21-02`/`w21-04`/`w21-05`/`w21-06`), consuming S1/S2 primitives (`useTooltipTrigger`, `<InlineSymbol>`, `<SpiritStoneAmount>`, `warmImageUrls`) with **zero overlapping writable paths across all 13 Wave 21 lanes** and **zero breaking `sim-api` wire changes**.

---

## 1. Executive Summary & Lane Counts

| Lane | Domain | P0 | P1 | P2 | Total | Dedicated Regression Test |
|---|---|---:|---:|---:|---:|---|
| `w21-07-hud-modals-obs` | Top Bar, Right Rail, Outliner, Modals, Settings & Observer | 0 | 9 | 6 | **15** | `v2/apps/web/tests/wave21_hud_modals_obs.test.ts` |
| `w21-08-char-inv-beasts` | Character (5 Tabs), Inventory, Spirit Beasts & Colonies | 1 | 13 | 4 | **18** | `v2/apps/web/tests/wave21_char_inv_beasts.test.ts` |
| `w21-09-abode-craft` | Cave Abode, Refining / Alchemy & Talismans | 1 | 6 | 5 | **12** | `v2/apps/web/tests/wave21_abode_craft.test.ts` |
| `w21-10-sect-market-barter` | Sect (Rogue & Member), Local Market & Barter | 0 | 7 | 5 | **12** | `v2/apps/web/tests/wave21_sect_market_barter.test.ts` |
| `w21-11-econ-auction-wiki` | Economy, Auction House & Wiki (`F1` Dao Codex) | 3 | 5 | 3 | **11** | `v2/apps/web/tests/wave21_econ_auction_wiki.test.ts` |
| `w21-12-world-endgame` | Places, Provinces, Quests, News, Relationships, Finder, Legends, Codex, Rankings, Tribulation, Succession | 1 | 11 | 5 | **17** | `v2/apps/web/tests/wave21_world_endgame.test.ts` |
| **Subtotal (6 Web Lanes)** | **All Part 2 UI Surfaces (Stage S3)** | **6** | **51** | **28** | **85** | **6 new `wave21_*.test.ts` suites** |
| `w21-00-rust-ui` *(Handoff — Tier A)* | Disjoint zero-`sim-api` Rust view fixes (`sim-session/src/**` only; zero overlap with Part 1's `host_views.rs`/`tooltips.rs`) | 0 | 5 | 0 | **5** | `cargo test -p sim-session` |
| `w21-00-rust-ui` *(Handoff — Tier B)* | Optional strictly-additive (`#[serde(default)]`) DTO enrichments | — | — | — | **6 opt.** | Optional; all web lanes work cleanly without Tier B |

---

## 2. Cross-Part Ownership Boundary & Reconciled Handoffs (Zero File Collision with `PLAN_PART1_CORE.md`)

Every writable path below was verified on disk under `v2/` and reconciled line-for-line against `PLAN_PART1_CORE.md` (#954):

| File / Directory | Sole Owner | Reconciled Coverage / Handoff Note |
|---|---|---|
| `v2/apps/web/src/theme/**`, `src/ui/hud/hud_chrome.css`, `src/ui/shell/{ShellWindowHosts.tsx,WindowHostFooterContext.tsx}`, `src/ui/components/{RosewoodModalFrame.tsx,CapsuleSwitch.tsx}` | **`w21-01-theme-motion`** *(Part 1 S1)* | Already owns global `.ttd-btn:disabled` dark-chrome fix (`W21-01-04`), `.ttd-v1-*`/modal transitions & `:focus-visible` (`W21-01-01..03`), `--range-pct` slider track CSS (`W21-01-06`), `hud_chrome.css` `.ttd-portrait-plaque` overhang / `32×32px` `.ttd-topbar-micro-btn` / `min-height` scale fix (`W21-01-08`), and `ShellWindowHosts` `newsUnreadCount` forwarding (`W21-01-09`). **2 small additions for `w21-01`:** (a) add `width: 100%; box-sizing: border-box;` on `.ttd-input` (`kit_ornaments.css:418-427`, U14 P1-1 / U15 P2-2); (b) set `el.inert = activeFull !== null || hasBlockingModal` in `ShellWindowHosts.tsx:203-207` (U16 P1-08). |
| `v2/apps/web/src/ui/tooltip/**`, `src/ui/components/{WindowTooltipPortal.tsx,use_tooltip_trigger.ts,ItemCardView.tsx}`, `src/ui/overlays/{MapContextMenu.tsx,map_context_actions.ts}`, `src/ui/turn/TurnControls.tsx`, `src/ui/hud/use_shell_hotkeys.ts`, `src/App.tsx` | **`w21-02-tooltips`** *(Part 1 S2)* | Already owns `useTooltipTrigger` (`W21-02-03`), `MapContextMenu` top safe inset (`W21-02-02`), `TurnControls` clickable reminder pip + `App.tsx` `newsUnreadCount` (`W21-02-07`), and `use_shell_hotkeys.ts` `F1` side-panel fix (`W21-02-08`). **2 small additions for `w21-02` in `use_shell_hotkeys.ts`:** (a) lines `349-354` pass `{ page: lk === "s" ? "save" : "load" }` to `openOverlay("game_menu", "", ...)` on `Ctrl+S`/`Ctrl+L` (U16 P1-05); (b) line `119` exclude `"god_mode"` from `blockingModalIds` (`overlayIds.filter((id) => id !== "god_mode")`) so `GodModeDrawer` stays non-blocking for shell/Observer hotkeys while remaining Esc-closable when no higher modal/panel is focused (U16 P1-04). |
| `v2/apps/web/vite.config.ts`, `src/main.tsx`, `src/l10n/{markup,index}.ts`, `src/ui/components/{asset_resolvers.ts,EntityLink.tsx,index.ts,InlineSymbol.tsx,asset_preloader.ts}`, `v2/tools/qa/ui_live_probe.mjs` | **`w21-03-icons-artwork`** *(Part 1 S1)* | Already owns `/assets/*` HTTP caching + `asset_preloader.ts` (`warmImageUrls`), `ui_live_probe.mjs` decode-wait & `btn-fight-back-map` combat exit (`W21-03-01..02`), 731 `named_*.png` icons (`W21-03-03`), `<InlineSymbol>` + `RichMarkupText` inline icons (`W21-03-04`), and `<SpiritStoneAmount>` (`W21-03-05`). **1 tiny addition for `w21-03`:** add `sable`/`marten` → `family_sable_marten.webp` in `asset_resolvers.ts:459-469` (U10 P2-06). |
| `v2/apps/web/src/render/map/**`, `src/ui/hud/{MapBottomBar.tsx,MapFloatingLabels.tsx}` | **`w21-04-map-lenses`** *(Part 1 S2)* | Already owns `MapBottomBar` lane centering and `sect_realms` `"Realms"` legend header (U05 P1-04, P2-01). |
| `v2/apps/web/src/render/dao_do/**`, `src/ui/windows/dao_do/**` *(includes `WayGlimpseModal.tsx`, `WayGlimpseCard.tsx`)* | **`w21-05-dao-do`** *(Part 1 S2)* | **Handoff to `w21-05`:** Add `useModalFocusTrap` to `WayGlimpseModal.tsx:18,73` (U16 P1-08) and replace literal `"✓"` with `<InlineSymbol>` in `WayGlimpseCard.tsx:165` (U16 P2-05). |
| `v2/apps/web/src/ui/shell/WindowIconRail.tsx` & `v2/apps/web/src/ui/outliner/{FirstStepsCard.tsx,OutlinerPanel.tsx}` | **`w21-07-hud-modals-obs`** *(Part 2 S3)* | Explicitly excluded from `w21-01` in `PLAN_PART1_CORE.md`. |
| `v2/apps/web/src/ui/widgets/LineageTreeCanvas.tsx` | **`w21-08-char-inv-beasts`** *(Part 2 S3)* | Sole owner for optional `nodeMinWidth`/`nodeMaxWidth` props (backward-compatible; `w21-12` consumes read-only). |
| `v2/apps/web/src/ui/overlays/{PlacesPanelOverlay.tsx,PlacesLedgerList.tsx,places_discovery_section.tsx,world_static_atlas.ts}`, `src/ui/components/PlaceLandPlate.tsx`, `src/ui/hud/ProvinceLedgerPanel.tsx` | **`w21-12-world-endgame`** *(Part 2 S3)* | Actual disk location for Places (no `windows/places/` dir exists). `PlaceLandPlate.tsx` is imported exclusively by `PlacesPanelOverlay.tsx` and `ProvincePlacesTab.tsx` (both `w21-12`). |
| `v2/crates/sim-session/src/{host_views.rs,views/tooltips.rs,views/world_map_w13_tests.rs}` | **`w21-00-rust-ui`** *(Part 1 S1)* | Already owns `tooltips.rs` `"1 places"` / zero-pop breakdown (`W21-00-05`) and live `item:i*` lookup (`W21-00-04` — add `cong_phap` manual template lookup alongside `db.items`). Part 2's 5 Tier-A Rust items touch strictly disjoint `sim-session` files. |

### Dropped False Positives & P3 Noise (Excluded Per Rule 1)
- **Dropped:** `divider_brass_filigree.png` `misalignedInlineIcons` (`centerOffsetPx: -184` in `map_context_menu`) — confirmed telemetry false positive (U05 §6).
- **Dropped:** `failedRequests` (`6` `.ogg` `net::ERR_ABORTED`) — expected browser abort noise during rapid scene/capture switches; zero broken audio files (U05 §6, U16 §1.2).
- **Dropped:** Stale `v2-1080p-post` screenshot misses framed as "404 missing files" — 100% of referenced icons/portraits/art exist under `assets/`; retained ONLY the real fixes (window-local `warmImageUrls`/`decoding="sync"`/fallbacks + `W21-03-01..02` caching/probe fixes).
- **Dropped:** `COUNTRY` badge rename on `MapContextMenu` (handled in `W21-02-02`).
- **Re-attributed:** `win_character_finder` telemetry `emojiHits: ["✓"]` comes from `FirstStepsCard.tsx:241` (`W21-07-10`), NOT `character_finder` (`w21-12`).

---

## 3. Stage S3 Lane Plans (Strictly Disjoint Writable Paths)

---

### Lane `w21-07-hud-modals-obs` — HUD Chrome, Right Rail, Outliner, Modals, Settings & Observer

#### Exact Writable Paths (Verified Existing on Disk — Zero Overlap with Part 1)
- `v2/apps/web/src/ui/hud/TopHudBar.tsx`
- `v2/apps/web/src/ui/hud/RightRailStack.tsx`
- `v2/apps/web/src/ui/hud/PlayerPortraitDock.tsx`
- `v2/apps/web/src/ui/hud/OnboardingHintBanner.tsx`
- `v2/apps/web/src/ui/hud/AlertRow.tsx`
- `v2/apps/web/src/ui/hud/hud_layout_math.ts`
- `v2/apps/web/src/ui/hud/ObserverClockBar.tsx`
- `v2/apps/web/src/ui/hud/ObserverHudSuite.tsx`
- `v2/apps/web/src/ui/hud/ObserverSpotlightStrip.tsx`
- `v2/apps/web/src/ui/hud/ObserverWatchlistPopover.tsx`
- `v2/apps/web/src/ui/hud/ObserverWorldPulseDock.tsx`
- `v2/apps/web/src/audio/MusicPlayerWidget.tsx`
- `v2/apps/web/src/ui/shell/WindowIconRail.tsx`
- `v2/apps/web/src/ui/outliner/FirstStepsCard.tsx`
- `v2/apps/web/src/ui/outliner/OutlinerPanel.tsx`
- `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx`
- `v2/apps/web/src/ui/overlays/hud_overlays_observer.tsx`
- `v2/apps/web/src/ui/overlays/hud_overlays_helpers.ts`
- `v2/apps/web/src/ui/overlays/GameMenuOverlay.tsx`
- `v2/apps/web/src/ui/overlays/GameMenuMainPage.tsx`
- `v2/apps/web/src/ui/overlays/GameMenuSaveList.tsx`
- `v2/apps/web/src/ui/overlays/GameMenuCreditsPage.tsx`
- `v2/apps/web/src/ui/overlays/GameMenuAudioStrip.tsx` *(delete unused 195-LOC file)*
- `v2/apps/web/src/ui/overlays/TitleLandingPage.tsx`
- `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx`
- `v2/apps/web/src/ui/overlays/EventDialogueModal.tsx`
- `v2/apps/web/src/ui/overlays/EventModalSections.tsx`
- `v2/apps/web/src/ui/overlays/EventMercySection.tsx`
- `v2/apps/web/src/ui/overlays/PerkPickerOverlay.tsx`
- `v2/apps/web/src/ui/overlays/ObserverJournalOverlay.tsx`
- `v2/apps/web/src/ui/overlays/GodModeDrawer.tsx`
- `v2/apps/web/src/ui/overlays/god_mode_catalog.ts`
- `v2/apps/web/src/ui/overlays/god_mode_sculpt_tab.tsx`
- `v2/apps/web/src/ui/overlays/god_mode_weave_tab.tsx`
- `v2/apps/web/src/ui/overlays/god_mode_world_forge_tab.tsx`
- `v2/apps/web/src/ui/overlays/god_mode_seeds_section.tsx`
- `v2/apps/web/src/ui/settings/SettingsModal.tsx`
- `v2/apps/web/src/ui/settings/SettingsControls.tsx`
- `v2/apps/web/src/ui/settings/SettingsGameplaySection.tsx`
- `v2/apps/web/src/ui/settings/SettingsRetreatSection.tsx`
- `v2/apps/web/src/ui/settings/settings_helpers.ts`
- `v2/apps/web/tests/wave21_hud_modals_obs.test.ts` *(new test file)*

*(Explicitly EXCLUDED: `hud_chrome.css` → `w21-01`; `use_shell_hotkeys.ts` → `w21-02`; `MapContextMenu.tsx`/`map_context_actions.ts`/`TurnControls.tsx`/`App.tsx` → `w21-02`; `MapBottomBar.tsx`/`MapFloatingLabels.tsx` → `w21-04`; `WayGlimpse*` → `w21-05`; `Places*` → `w21-12`.)*

#### Canonical Items (`15`: `P0=0`, `P1=9`, `P2=6`)

- **`W21-07-01` [P1] (U05 P1-03) — Viewport-height-aware right rail & non-clipping `RightRailStack` at `1280×720` and `1600×900`**
  - **Root Cause:** `WindowIconRail.tsx:280-281` stays in tall 1-col mode whenever `measuredVh >= 760`, leaving `900 - 641 - 140 = 119px` in `RightRailStack.tsx:49-52` at `1600×900` (clipping `FirstStepsCard` + `OutlinerPanel`) and `161px` at `1280×720`.
  - **Exact Files:** `v2/apps/web/src/ui/shell/WindowIconRail.tsx:280-296`, `v2/apps/web/src/ui/hud/RightRailStack.tsx:49-52`, `v2/apps/web/src/ui/outliner/OutlinerPanel.tsx`.
  - **Fix:** Raise the 1-col desktop height threshold in `WindowIconRail.tsx:281` from `760` to `980` so `1600×900` laptops switch cleanly to compact 2-col mode (~`225px` vertical height reclaimed), and add a clean collapsible toggle + scroll-affordance indicator on `RightRailStack` / `OutlinerPanel` so `FirstStepsCard` and pinned rows never clip blindly at `1280×720` or `1600×900`.

- **`W21-07-02` [P1] (U05 P1-04) — Center `OnboardingHintBanner` inside the unobstructed bottom lane (zero `TurnControls` overlap at `1280×720`)**
  - **Root Cause:** `HudOverlaysMount.tsx:559-560` anchors `OnboardingHintBanner` at `left: "50%; transform: translateX(-50%)"` with `maxWidth: "min(680px, calc(100vw - 440px))"`. At `1280×720`, the open lane between `PlayerPortraitDock` (`112px`) and `TurnControls` (`348px`) is `x: 112..932` (center `522px`), causing a `36px` horizontal and `4px` vertical overlap with `TurnControls`.
  - **Exact Files:** `v2/apps/web/src/ui/hud/hud_layout_math.ts:43-68`, `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx:559-567`.
  - **Fix:** Export `computeBottomLaneBounds(viewportWidth)` in `hud_layout_math.ts` bounded between portrait (`112px`) and End Turn dock (`348px` desktop / `296px` compact), center `OnboardingHintBanner` at `laneCenterPx` with `maxWidth: Math.min(640, laneWidthPx - 16)`, and raise `computeHintBottomPx` minimum clearance to `128px` so zero overlap occurs at `1280×720`.

- **`W21-07-03` [P1] (U05 P1-05, P2-08) — Fix duplicate `F` hotkey in `"More..."`, add outside-click dismiss & group lifecycle preview routes**
  - **Root Cause:** `WindowIconRail.tsx:71` (`Character Finder`) and `:77` (`Refining`) both advertise `hotkey: "F"`, whereas Mortal mode binds `F` to `refining` and `Ctrl+F` to `character_finder`. `WindowIconRail.tsx:310-325` also lacks an outside-pointerdown dismiss listener for `rail-more-drawer` and mixes routine tools with lifecycle screens (`Fight`/`Tribulation`/`Succession`, `:75,79-80`).
  - **Exact File:** `v2/apps/web/src/ui/shell/WindowIconRail.tsx:69-81,310-325`.
  - **Fix:** Render `hotkey: observerMode ? "F" : "Ctrl+F"` for `character_finder`; add a capture-phase outside-pointerdown listener closing `rail-more-drawer`; and visually separate lifecycle preview routes (`Fight`, `Tribulation`, `Succession`) beneath a subtle brass section divider inside `"More..."`. *(Note: `F1` hint-slug fix in `use_shell_hotkeys.ts` is already owned by `W21-02-08`.)*

- **`W21-07-04` [P1] (U16 P1-02) — Restore starting Spirit Stones, stipends/herbs & difficulty tags on `TitleNewGameModal` Origin cards**
  - **Root Cause:** `TitleLandingPage.tsx:219-277` renders only `orig.name` and a vague 1-line `orig.summary`, stripping v1 `29_menu_new_game.png`'s difficulty badges (`Hardest · Rogue underdog`, `Guided · Sect stipend & missions`, etc.) and concrete starting stats/resources (`30 Spirit Stones · 2 Qi-Gathering Herbs · +5 Fortune`, `65 Spirit Stones · 18 LT/yr Stipend`, etc.).
  - **Exact Files:** `v2/apps/web/src/ui/overlays/TitleLandingPage.tsx:219-277`, `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx`.
  - **Fix:** Enrich origin cards (keyed by canonical `origin_id`, localized EN/VI/ZH) with difficulty badge pill and itemized starting Spirit Stones / stipend / items / perks bullets matching v1.

- **`W21-07-05` [P1] (U16 P1-03) — Wire all 4 dropped Observer Mode callbacks (`Rankings`, `Watchlist`, `Follow`, `Character Finder`)**
  - **Root Cause:** `HudOverlaysMount.tsx:457-485` omits `onOpenRankings` on `ObserverClockBar` and omits `onFollowEntity` + `onOpenFinder` on `ObserverWatchlistPopover`; `hud_overlays_observer.tsx:194-200` omits `onOpenWatchlist` on `ObserverSpotlightStrip`.
  - **Exact Files:** `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx:457-485`, `v2/apps/web/src/ui/overlays/hud_overlays_observer.tsx:194-200`.
  - **Fix:** Pass `onOpenRankings={() => onOpenWindow("rankings", "", "")}` to `ObserverClockBar`, `onFollowEntity={handleFollowSpotlight}` + `onOpenFinder={() => { setWatchlistOpen(false); onOpenWindow("character_finder", "", ""); }}` to `ObserverWatchlistPopover`, and `onOpenWatchlist={() => setWatchlistOpen(true)}` through `ObserverSideChrome` to `ObserverSpotlightStrip`.

- **`W21-07-06` [P1] (U16 P1-04, P2-06) — Fix `GodModeDrawer` docking overlap, header wrap, disabled `Branch` & missing `Secondary` picker**
  - **Root Cause:** `GodModeDrawer.tsx:48-60` docks with `bottom: 12`, covering `FirstSteps` / `TurnControls` in mortal mode; header controls (`:224-264`) wrap `"Thiên Đạo"` onto 2 lines inside `340px`; permanently disabled `Branch` stands out awkwardly; and `:385` omits `onPickSecondary` despite `openPickerFor("secondary", ...)` at `:157`. *(Paired with `w21-02`'s `use_shell_hotkeys.ts:119` non-blocking exclusion for `"god_mode"`.)*
  - **Exact Files:** `v2/apps/web/src/ui/overlays/GodModeDrawer.tsx:48-60,224-264,345-395`, `v2/apps/web/src/ui/overlays/god_mode_sculpt_tab.tsx`.
  - **Fix:** Constrain drawer `bottom` to `132px` when mortal `TurnControls` is active (`16px` in Observer mode); add `whiteSpace: "nowrap"` + compact header chrome (hide or cleanly mute unimplemented `Branch`); and wire `onPickSecondary={() => openPickerFor("secondary", "companion")}` on tabs accepting `secondary_id`.

- **`W21-07-07` [P1] (U16 P1-06) — Replace native browser checkboxes in `ObserverWatchlistPopover` Auto-Pause with `<CapsuleSwitch>`**
  - **Root Cause:** `ObserverWatchlistPopover.tsx:315` (`Spoiler-safe duel headlines`) and `:336` (all `TRIGGER_GROUPS` rows) use raw `<input type="checkbox">`, rendering bright OS-blue boxes on warm parchment.
  - **Exact File:** `v2/apps/web/src/ui/hud/ObserverWatchlistPopover.tsx:314-345`.
  - **Fix:** Replace every `<input type="checkbox">` with `<CapsuleSwitch>` (preserving `data-testid="toggle-auto-pause-${tr.key}"` and localized `on`/`off` labels).

- **`W21-07-08` [P1] (U16 P1-07) — Sync `TitleNewGameModal` `Copy Seed` and footer readout to live edited World Seed input**
  - **Root Cause:** `TitleNewGameModal.tsx:122` locks `displaySeed = data?.current_seed ?? "7"`; `handleCopySeed` (`:183-192`) and footer (`:236`) ignore custom seeds typed into `#title-seed-input`.
  - **Exact File:** `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx:122,183-192,236`.
  - **Fix:** Track live `seedDraft` from `#title-seed-input` and use `const activeSeed = seedDraft.trim().length > 0 ? seedDraft.trim() : displaySeed` in both `handleCopySeed()` and the footer readout.

- **`W21-07-09` [P1] (U16 P1-09, P2-01, P2-02, P2-10; U01-P2-02 handoff) — Polish `SettingsModal` header filter, footer seed, notification stub, switch alignment, focus & `--range-pct` slider fills**
  - **Root Cause:** `SettingsModal.tsx:325` orphans `headerFilter` in the body instead of `RosewoodModalFrame`'s `headerRight` slot; `:291` drops World Seed + `Copy Seed` from footer; `:400-407` renders a fake `(0 muted)` accordion stub; `:176-177` focuses `btn-close-settings` on open; `SettingsGameplaySection.tsx:190` jams `Reset Seen Hints` beside the switch; `SettingsRetreatSection.tsx:262,270` omits `on`/`off` `stateLabel`; and range sliders in `SettingsControls.tsx` do not bind `--range-pct` for `W21-01-06`'s dynamic brass fill.
  - **Exact Files:** `v2/apps/web/src/ui/settings/{SettingsModal.tsx:176-177,279-330,395-415,SettingsControls.tsx,SettingsGameplaySection.tsx:190,SettingsRetreatSection.tsx:262,270}`.
  - **Fix:** Pass `headerRight={headerFilter}` to `<RosewoodModalFrame>`; add `World seed` + `Copy Seed` to `footerNode`; remove the fake `(0 muted)` stub (replace with honest concise Quiet-Season summary hint); place `Reset Seen Hints` on its own tidy secondary row; add `stateLabel={onOff(...)}` on Retreat switches; bind `style={{ "--range-pct": `${pct}%` } as CSSProperties}` on every `<input type="range">`; and focus the Filter input on open instead of `btn-close-settings`.

- **`W21-07-10` [P2] (U14 P2-6, U16 P2-05, U03-P1-02 handoff) — Replace raw `"✓"`/`"○"`/`"▲"` dingbats with `<InlineSymbol>` & clean English New Game jargon**
  - **Root Cause:** Telemetry records `emojiHits` from `FirstStepsCard.tsx:241` (`"✓"`/`"○"`), `TitleNewGameModal.tsx:329-397` (`7` `"✓"`), `PerkPickerOverlay.tsx:422`, and `TopHudBar.tsx:282` (`"▲"`). English New Game strings also inject unexplained Vietnamese terms and undefined `(NA & HT)` acronym.
  - **Exact Files:** `v2/apps/web/src/ui/outliner/FirstStepsCard.tsx:241`, `v2/apps/web/src/ui/hud/TopHudBar.tsx:282`, `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx:329-397`, `v2/apps/web/src/ui/overlays/PerkPickerOverlay.tsx:422`.
  - **Fix:** Replace all raw dingbats with painted `<InlineSymbol>` presets from `w21-03` (`check_done`, `trend_up`, brass ring `<span>`), and expand `(NA & HT)` → `(Nascent Soul & Deity Transformation)` with clear English glosses for playthrough/birth modes.

- **`W21-07-11` [P2] (U16 P2-04, P2-10) — Deduplicate `TitleNewGameModal` double toggles, triple dismiss chrome & initial focus**
  - **Root Cause:** `TitleNewGameModal.tsx:202,221,321,393` renders redundant `<CapsuleSwitch>` controls directly above full-width `Play Style` and `Heavenly Tribulation` cards, exposes 3 redundant close controls (`Back`, `Continue`, `×`) when in-game, and focuses `Load Save` instead of protagonist name.
  - **Exact File:** `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx:195-235,315-400`.
  - **Fix:** Remove the duplicate `<CapsuleSwitch>` controls (one authoritative control per option); drop duplicate `Continue` when in-game `Back` + `×` are mounted; and focus `#title-name-input` on open when `view === "new_game"`.

- **`W21-07-12` [P2] (U16 P2-03, P2-09) — Localize Game Menu Observer toggle, differentiate Save vs Load list & delete dead `GameMenuAudioStrip.tsx`**
  - **Root Cause:** `GameMenuMainPage.tsx:193,207` hardcodes English `"Observer: ON/OFF"` outside `uiText(...)`; `GameMenuOverlay.tsx:516` shows identical Save and Load row actions on both pages; and `GameMenuAudioStrip.tsx` (195 LOC) has 0 callers repo-wide.
  - **Exact Files:** `v2/apps/web/src/ui/overlays/{GameMenuMainPage.tsx:190-212,GameMenuOverlay.tsx:510-530,GameMenuSaveList.tsx,GameMenuAudioStrip.tsx}`.
  - **Fix:** Localize `"Observer: ON/OFF"` via `uiText(...)`; pass `mode: "save" | "load"` into `GameMenuSaveList` emphasizing `Overwrite` on Save vs `Load` on Load; and delete unused `GameMenuAudioStrip.tsx`.

- **`W21-07-13` [P2] (U16 P2-07, U04-P2-04 handoff) — Unify `ObserverJournalOverlay` onto `<RosewoodModalFrame>` & add explicit `objectPosition` on overlay banner plates**
  - **Root Cause:** `ObserverJournalOverlay.tsx:72,297-365` bypasses `<RosewoodModalFrame>`, uses raw `<select>`, and exposes bare `p1 / s1 / l1` text inputs; 5 overlay `objectFit: "cover"` plates omit explicit focal `objectPosition` (`TitleNewGameModal.tsx:211`, `GameMenuOverlay.tsx:406`, `ObserverWorldPulseDock.tsx:147`, `GodModeDrawer.tsx:264`, `ObserverJournalOverlay.tsx:167`).
  - **Exact Files:** `v2/apps/web/src/ui/overlays/{ObserverJournalOverlay.tsx:70-175,290-370,TitleNewGameModal.tsx:211,GameMenuOverlay.tsx:406,GodModeDrawer.tsx:264}`, `v2/apps/web/src/ui/hud/ObserverWorldPulseDock.tsx:147`.
  - **Fix:** Wrap `ObserverJournalOverlay` in `<RosewoodModalFrame variant="parchment">` with `useModalFocusTrap` and `material_picker` target buttons; add explicit tuned `objectPosition` (`"50% 35%"` / horizon-safe) on all 5 overlay banner plates.

- **`W21-07-14` [P2] (U16 P2-08) — Deduplicate `ObserverWorldPulseDock` stories, route `[Open]` to the actual entity & add `Map` locate**
  - **Root Cause:** `ObserverWorldPulseDock.tsx:114,251,334` duplicates the top 2 `feed` rows as `Stories to Watch` without a `Map` locate action, and `hud_overlays_observer.tsx:234-238` sends `[Open]` generically to `world_legends`.
  - **Exact Files:** `v2/apps/web/src/ui/hud/ObserverWorldPulseDock.tsx:110-130,245-345`, `v2/apps/web/src/ui/overlays/hud_overlays_observer.tsx:225-242`.
  - **Fix:** Exclude featured `stories` IDs from the lower `feed` list; add a compact `Map` button when a row carries a place/province ID; and route `[Open]` to the row's referenced `character` / `sect` / `places` / `economy` / `world_legends`.

- **`W21-07-15` [P2] (U02-P1-04 handoff) — Replace native `title=` attributes with `useTooltipTrigger` across HUD & rail controls**
  - **Root Cause:** `TopHudBar.tsx` (8), `WindowIconRail.tsx` (4), `ObserverClockBar.tsx` (7), `AlertRow.tsx` (3), `PlayerPortraitDock.tsx` (3), `MusicPlayerWidget.tsx` (3), and `OutlinerPanel.tsx` use slow native OS `title=` tooltips instead of Rosewood `TooltipLayer`.
  - **Exact Files:** `v2/apps/web/src/ui/hud/{TopHudBar.tsx,ObserverClockBar.tsx,AlertRow.tsx,PlayerPortraitDock.tsx}`, `v2/apps/web/src/ui/shell/WindowIconRail.tsx`, `v2/apps/web/src/ui/outliner/OutlinerPanel.tsx`, `v2/apps/web/src/audio/MusicPlayerWidget.tsx`.
  - **Fix:** Wire `useTooltipTrigger` (from `w21-02-tooltips`) onto all listed HUD/rail/music controls, removing native `title=` attributes while preserving `newsUnreadCount` badge rendering in `WindowIconRail.tsx:407`.

#### Finish Check & Regression Test (`w21-07-hud-modals-obs`)
- Create `v2/apps/web/tests/wave21_hud_modals_obs.test.ts` verifying:
  1. `computeBottomLaneBounds(1280)` keeps `OnboardingHintBanner` strictly left of `TurnControls` (`xEnd <= 932`) and `computeHintBottomPx` clears `124px`.
  2. `WindowIconRail` switches to compact 2-col at `1600×900`, shows `Ctrl+F` (Mortal) / `F` (Observer) for `character_finder` (zero duplicate `F`), and separates lifecycle routes.
  3. `ObserverWatchlistPopover` renders `<CapsuleSwitch>` (zero `<input type="checkbox">`).
  4. `TitleNewGameModal` renders Origin difficulty + starting resource bullets, live `Copy Seed` reflects edited seed, and zero raw `"✓"`/`"○"`/`"▲"` exist across `FirstStepsCard`, `TopHudBar`, `TitleNewGameModal`, `PerkPickerOverlay`.
  5. `SettingsModal` places filter in `headerRight`, shows seed in footer, binds `--range-pct` on sliders, and omits `(0 muted)` stub; `GameMenuAudioStrip.tsx` is deleted.
  6. Strict LF (`0` CR), `<= 600` LOC per file, zero raw `#hex`, zero `any`.
- Run: `node --test v2/apps/web/tests/wave21_hud_modals_obs.test.ts v2/apps/web/tests/wave20_hud_rail_parity.test.ts v2/apps/web/tests/wave20_modals_parity.test.ts` and `pnpm --dir v2 --filter web typecheck`.

---

### Lane `w21-08-char-inv-beasts` — Character (All 5 Tabs), Inventory & Spirit Beasts / Insect Colonies

#### Exact Writable Paths (Verified Existing on Disk)
- `v2/apps/web/src/ui/windows/character/**`
- `v2/apps/web/src/ui/windows/inventory/**`
- `v2/apps/web/src/ui/windows/beasts/**`
- `v2/apps/web/src/ui/widgets/LineageTreeCanvas.tsx` *(sole owner — backward-compatible optional node-width props)*
- `v2/apps/web/tests/wave21_char_inv_beasts.test.ts` *(new test file)*

#### Canonical Items (`18`: `P0=1`, `P1=13`, `P2=4`)

- **`W21-08-01` [P0] (U09 P0-01, U10 P1-04, U04-P1-02/P2-02 handoff) — Eliminate first-open blackout across Character/Inventory/Beasts, tighten portrait apertures & remove Inventory `useEffect` jump**
  - **Root Cause:** Character Overview (`CharacterPortraitFrame.tsx`, `LeftCol`, `MidCards`, `CongPhapCard`), Inventory (`InventoryKindGrid.tsx`, `InventoryEquipmentStrip.tsx`), and Beasts (`beasts/route.tsx`) render uncached `<img>` tags inside dark lacquer sockets with zero predecode warming, zero `decoding="sync"`, and missing `onError` on `frame_portrait_realm_*`. `inventory/route.tsx:168-172` auto-selects the first visible item inside `useEffect`, causing a first-paint layout jump.
  - **Exact Files:** `v2/apps/web/src/ui/windows/character/{CharacterPortraitFrame.tsx,CharacterOverviewLeftCol.tsx,CharacterOverviewMidCards.tsx,CharacterOverviewCongPhapCard.tsx,portrait_resolver.ts,route.tsx}`, `v2/apps/web/src/ui/windows/inventory/{route.tsx:168-172,InventoryKindGrid.tsx,InventoryEquipmentStrip.tsx}`, `v2/apps/web/src/ui/windows/beasts/route.tsx`.
  - **Fix:** Call `warmImageUrls(...)` (from `w21-03` `asset_preloader.ts`) on mount for each window's icon/portrait URLs, set `decoding="sync"` on `<=64px` icon sockets, reveal portrait cleanly over monogram fallback with `onError` guard on `frame_portrait_realm_*`, tighten `REALM_FRAME_APERTURES` in `portrait_resolver.ts` to eliminate thin dark frame seams, and derive Inventory's default `selectedItemId` synchronously during render (`selectedItemId ?? (userClosedDetail ? null : stackedVisible[0]?.item.id ?? null)`).

- **`W21-08-02` [P1] (U09 P1-01) — Fit `CÔNG PHÁP` `Change` buttons & `Not slotted` row above the `1920×1080` footer fold**
  - **Root Cause:** At `1080p`, `CÔNG PHÁP` `Change` buttons peek out only `5px` (`y=887..891`) above the footer gold line (`y=892`), and `Not slotted` (`CharacterOverviewCongPhapCard.tsx:314-339`) is 100% clipped below fold.
  - **Exact Files:** `v2/apps/web/src/ui/windows/character/{character_styles.ts,CharacterPortraitFrame.tsx,CharacterOverviewTab.tsx,CharacterOverviewCongPhapCard.tsx:314-339}`.
  - **Fix:** Reclaim ~55px of Overview vertical rhythm at `1080p`: adjust portrait height `266px → 234px`, compact `charCongPhapCardStyle` `minHeight` (`136px → 108px`), and tighten inner gaps (`8px → 6px`) so all 3 `Change` buttons and `Not slotted` sit cleanly above `y=892`.

- **`W21-08-03` [P1] (U09 P1-02, U02-P1-01/P1-04 handoff) — Wire `useTooltipTrigger` + `BreakdownTable` across all 5 Character tabs & remove raw `person_id` `title=` leaks**
  - **Root Cause:** Zero files in `windows/character/` wire rich tooltips (leaving all 6 Vitals, Cultivation bar/rate, Equipment `GEAR`, and Biography ties/manuals blank, and Thiên Phú / Linh Căn / Công Pháp on native `title=`), while `CharacterBiographyTab.tsx:106` and `character/route.tsx:199` expose raw `title={data.person_id}`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/character/{route.tsx:199,CharacterOverviewTab.tsx:148-228,CharacterOverviewLeftCol.tsx,CharacterOverviewMidCards.tsx:378-430,CharacterOverviewCongPhapCard.tsx,CharacterCombatTab.tsx,CharacterEquipmentTab.tsx:143-174,CharacterBiographyTab.tsx:106,character_helpers.ts}`.
  - **Fix:** Wire `useTooltipTrigger` (from `w21-02`) with structured inline fallbacks + `CharacterView.stats` breakdowns + English glosses onto Thiên Phú, all 6 Vitals, Cultivation bar/rate, Linh Căn, Traits, Công Pháp cards, Combat stats, Equipment `GEAR`, and Biography ties/manuals; remove raw `title={data.person_id}` leaks.

- **`W21-08-04` [P1] (U09 P1-03) — Add Breakthrough / Bottleneck CTA inside Character Overview `CULTIVATION`**
  - **Root Cause:** `CharacterOverviewTab.tsx:223` shows only italic text `"ready for breakthrough"` with zero button or action despite `attempt_breakthrough` and `tribulation` navigation existing.
  - **Exact Files:** `v2/apps/web/src/ui/windows/character/{CharacterOverviewTab.tsx:195-238,route.tsx}`.
  - **Fix:** When `seasonsLeft === 0`, show a Breakthrough CTA directly inside `CULTIVATION`: for Golden Core+ (`realm_index >= 2`), open `"Prepare Tribulation ›"` (`navigateToWindow("tribulation")`); for `realm_index < 2`, provide a two-step inline confirm dispatching `{ kind: "attempt_breakthrough" }` with feedback notice + refetch.

- **`W21-08-05` [P1] (U09 P1-04) — Purge `"CharacterView"` / `"8-Phase Stat Sheet"` dev-leaks and 7/7 empty `FATE` placeholder rows**
  - **Root Cause:** `CharacterFateTab.tsx:27-88` renders 7 hardcoded `—` rows plus `"not yet exposed on CharacterView."`; `CharacterBiographyTab.tsx:85,245-246` leaks `"CharacterView"`; `CharacterCombatTab.tsx:264` shows `"8-Phase Stat Sheet"`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/character/{CharacterFateTab.tsx:27-88,CharacterBiographyTab.tsx:85,245-246,CharacterCombatTab.tsx:264}`.
  - **Fix:** Replace all DTO-gap notices with diegetic prose (zero `"CharacterView"` strings), replace the 7 empty `—` rows with a concise real-data `FATE & RECORD` summary until backend fields exist, and rename `"8-Phase Stat Sheet"` → `"Combat Stats"` (`vi: "Chỉ số chiến đấu"`, `zh: "斗法属性"`).

- **`W21-08-06` [P1] (U09 P1-05) — Fix misleading `LIFESPAN` bar gradient & surface real realm longevity caps (`120..2000y`)**
  - **Root Cause:** `CharacterFateTab.tsx:137` stretches jade→brass→cinnabar across the filled bar width (turning even `18/120` youth bars warning-red); `:102-104` skips `--ttd-danger-mid-bg`; `:140-179` omits lifespan caps already present in `cultivation_realms.json` (`120 / 200 / 500 / 1000 / 2000`).
  - **Exact File:** `v2/apps/web/src/ui/windows/character/CharacterFateTab.tsx:100-185`.
  - **Fix:** Use semantic solid fill keyed to `remPct` (jade `> 40%`, amber `15–40%`, cinnabar `<= 15%`), align `% left` pill with the same 3-tier danger tokens, and display real longevity caps (`120y → 200y (+80y)`, etc.) via `loadRealmLadderSpecs()`.

- **`W21-08-07` [P1] (U09 P1-06) — Fix `Equipment` `CRAFTS` sub-tab routing & make `GEAR` rows interactive with item artwork**
  - **Root Cause:** `CharacterEquipmentTab.tsx:32-38,116` omits target `section` on `navigateToWindow(cw.target, data.person_id)`, opening wrong default tabs for Alchemy/Formations; `:143-174` renders dead `GEAR` `<div>`s with keyword-guessed icons and zero inspect actions.
  - **Exact File:** `v2/apps/web/src/ui/windows/character/CharacterEquipmentTab.tsx:32-38,116,143-174`.
  - **Fix:** Pass explicit `section` (`"forge"`, `"alchemy"`, `"formation"`, `"plots"`) on `CRAFT_WAYS`; convert `GEAR` rows into clickable buttons opening Inventory on `g.item_id` with `useTooltipTrigger` and `resolveItemIcon` artwork.

- **`W21-08-08` [P1] (U09 P1-07, P2-07) — Group `CharacterCombatTab` stats, localize labels, anchor `BreakdownTable` inline & enrich `PLAIN ART PRIORITY`**
  - **Root Cause:** `CharacterCombatTab.tsx:79-135,256-281` renders one flat ungrouped 4-col grid with unlocalized ASCII labels, falls back to `badge_combat_jian.png`, and places `BreakdownTable` off-screen below the grid; `:204-251` renders bare `PLAIN ART PRIORITY` text.
  - **Exact File:** `v2/apps/web/src/ui/windows/character/CharacterCombatTab.tsx:79-285`.
  - **Fix:** Group stats into `Offence / Defence / Sustain / Resistances` with localized labels and distinct icons; render the active stat's `BreakdownTable` directly below its group band; and add art icons + empty-state guidance to `PLAIN ART PRIORITY`.

- **`W21-08-09` [P1] (U09 P1-08) — Require two-step confirmation on `Ascend to Observer View`**
  - **Root Cause:** `character/route.tsx:108-123,355-366` dispatches `set_observer_mode` immediately on a single click next to casual navigation links.
  - **Exact File:** `v2/apps/web/src/ui/windows/character/route.tsx:108-123,355-366`.
  - **Fix:** Add `armedObserver` two-step inline confirm + Cancel (matching `armedPossess` at `:125-143`).

- **`W21-08-10` [P1] (U10 P1-01, U02-P2-03/P2-06 handoff) — Wire `useTooltipTrigger` + `inlineFallback` & prefer `template_id` on Inventory tiles**
  - **Root Cause:** `InventoryKindGrid.tsx:250` calls `hoverWindowTooltip(\`item:${item.id}\`, ...)` with zero `inlineFallback` and no keyboard focus/`Q`/`F2` support.
  - **Exact Files:** `v2/apps/web/src/ui/windows/inventory/{InventoryKindGrid.tsx:246-254,inventory_helpers.ts}`.
  - **Fix:** Wire `useTooltipTrigger` passing `entityKey: \`item:${item.template_id ?? item.id}\`` and `inlineFallback: buildItemTooltip(item, lang)` (matching `ItemCardView.tsx:168-173`, paired with `W21-00-04` live `item:i*` lookup).

- **`W21-08-11` [P1] (U10 P1-02, P1-03) — Fix Inventory `SELECTED` badges, localized kinds, `Learn Manual` contradiction & enriched details**
  - **Root Cause:** `InventoryDetailPane.tsx:150-152` shows `CONTROLLED`/`UNCONTROLLED` on every non-artifact item; `:133,316,379` uses raw `humanizeSlug(item.kind)` (`"Cong Phap"`) plus `"T0"`, `"G0"`, `"30 LT"`; `:188-193,253-257` displays both `Manage` and `Learn Manual` on an already-equipped manual.
  - **Exact Files:** `v2/apps/web/src/ui/windows/inventory/{InventoryDetailPane.tsx:130-260,310-390,inventory_helpers.ts}`.
  - **Fix:** Gate `CONTROLLED`/`UNCONTROLLED` strictly to equipped wearable artifacts; localize kind/tier/grade labels via `ITEM_KIND_LABELS` + `<SpiritStoneAmount>`; disable/relabel `Learn Manual` as `"Already Known / Equipped"` when `item.equipped || item.known`; and render localized `stat_labels` (`W21-00-W01`) plus optional Tier-B `description`/`layers`/`granted_arts` when present.

- **`W21-08-12` [P1] (U10 P1-05, P1-06) — Fix Beasts `feedCoreCount` stack-qty bug and remove hardcoded `"Beast Pen: Abode"` / valueless `"Seasonal Upkeep"`**
  - **Root Cause:** `beasts/route.tsx:148-153` sets `feedCoreCount` to `feedIds.length` (stack count instead of summing `item.qty`); `:177` hardcodes `"Beast Pen: Abode"` even when no pen exists; `:400` prints bare `"Seasonal Upkeep"` with no value.
  - **Exact Files:** `v2/apps/web/src/ui/windows/beasts/{route.tsx:145-185,250-325,395-415,BeastDetailPane.tsx:120-256,beasts_logic.ts}`.
  - **Fix:** Sum `Math.max(1, Math.floor(item.qty))` across `feedIds` for `feedCoreCount`; label Abode link honestly (`"Beast Pen: Check Abode ›"` unless pen status is confirmed); display real upkeep (`<SpiritStoneAmount>` `0` when `beasts.length === 0 && colonies.length === 0`, or live value when Tier-B emits it — never valueless text); and render slot caps/mastery/combat stats/elements when present.

- **`W21-08-13` [P1] (U10 P1-07) — Wire `useTooltipTrigger` across Spirit Beasts & Colonies**
  - **Root Cause:** Zero rich tooltip triggers exist anywhere in `windows/beasts/`; 5 buttons rely on native `title=` and summary tiles/cards have zero hover explanations.
  - **Exact Files:** `v2/apps/web/src/ui/windows/beasts/{route.tsx,BeastRosterCard.tsx,ColonyRosterCard.tsx,BeastsTab.tsx,InsectsTab.tsx,BeastDetailPane.tsx,ColonyDetailPane.tsx}`.
  - **Fix:** Attach `useTooltipTrigger` with structured inline tooltips across all 4 summary tiles, Beast Pen & Upkeep pills, tabs, roster cards, and disabled action explanations (removing native `title=`).

- **`W21-08-14` [P1] (U10 P1-08) — Make Beast & Colony roster cards keyboard-accessible & reset `armedAction` + material selections on switch**
  - **Root Cause:** `BeastRosterCard.tsx:69` and `ColonyRosterCard.tsx:43` use non-keyboard `<article onClick>`; `BeastsTab.tsx:74-108` and `InsectsTab.tsx:79-98` retain `armedAction` and selected materials when switching companions.
  - **Exact Files:** `v2/apps/web/src/ui/windows/beasts/{BeastRosterCard.tsx:65-80,ColonyRosterCard.tsx:40-55,BeastsTab.tsx:70-115,InsectsTab.tsx:75-105}`.
  - **Fix:** Add `role="button"`, `tabIndex={0}`, and Enter/Space handlers on both roster cards; reset `armedAction` and material counts in `useEffect` whenever `selectedBeastId` / `selectedColonyId` changes.

- **`W21-08-15` [P2] (U09 P2-01..P2-06) — Character typography, technique art, tab ARIA/scroll-reset & `LineageTreeCanvas` props**
  - **Root Cause:** Duplicate `"Layer 2 L2"` (`CharacterOverviewTab.tsx:160`), `X0.90` vs `x1.13` (`CharacterOverviewMidCards.tsx:92`), hardcoded `" y "` (`character/route.tsx:205`), unguarded empty `nickname` (`CharacterBiographyTab.tsx:107`, `CharacterOverviewLeftCol.tsx:57`), generic book icons (`CharacterBiographyTab.tsx:266`, `CharacterCongPhapEditor.tsx:173`), missing roving-tabindex / `scrollTop` reset (`character/route.tsx:235-256`), and inline `!important` `<style>` (`CharacterBiographyTab.tsx:159`).
  - **Exact Files:** `v2/apps/web/src/ui/windows/character/{route.tsx:205,235-256,CharacterOverviewTab.tsx:160,CharacterOverviewMidCards.tsx:92,217-250,CharacterOverviewLeftCol.tsx:57,CharacterBiographyTab.tsx:107,159,266,CharacterCongPhapEditor.tsx:173}`, `v2/apps/web/src/ui/widgets/LineageTreeCanvas.tsx`.
  - **Fix:** Drop duplicate `L2`; normalize multiplier symbol to `×`; localize `"y left"`; guard `nickname.trim().length > 0`; switch Biography & Equipment manuals to `resolveTechniqueIconUrl`; add ArrowLeft/ArrowRight roving tabindex + `aria-controls` + `scrollTop = 0` on tab switch; and pass optional `nodeMinWidth`/`nodeMaxWidth` props on `LineageTreeCanvas.tsx` removing the inline `<style>` tag.

- **`W21-08-16` [P2] (U10 P2-01..P2-03, P2-07, P2-09) — Inventory rarity borders, terminology alignment, search count, empty-slot filter & `zh` comparison copy**
  - **Root Cause:** Equipped/selected overrides mask rarity color (`InventoryKindGrid.tsx:207-218`); `Appraised:` duplicates `value_lt` (`InventoryDetailPane.tsx:332-336`); `Manuals` tab vs `ARTS` heading mismatch; empty bag says `"No items match your search."` (`InventoryKindGrid.tsx:135`); no live match count; dead space when `Selected` is closed (`InventoryEquipmentStrip.tsx:114,188-198`); 6 comparison labels omit `zh` (`inventory_helpers.ts:445-482`); `"consumable"` excluded from `isUsableInventoryItem` (`inventory_logic.ts:341`).
  - **Exact Files:** `v2/apps/web/src/ui/windows/inventory/{InventoryKindGrid.tsx:135,207-218,InventoryDetailPane.tsx:332-336,InventoryEquipmentStrip.tsx:114,188-198,inventory_helpers.ts:43-50,106-112,445-482,inventory_logic.ts:341,route.tsx:257}`.
  - **Fix:** Preserve rarity color via outer focus halo / corner rarity pip; hide `Appraised:` when equal to `value_lt`; unify `Manuals` labels; distinguish empty satchel vs no search match + show live match count; allow empty equipped slots to filter left grid + render a compact `"Select an item"` card when `Selected` is closed; add `zh` args to all 6 comparison rows; and support `"consumable"` in `isUsableInventoryItem`.

- **`W21-08-17` [P2] (U10 P2-04, P2-05) — Fix Insect Colony `/ 500` progress bar, disabled `Evolve Swarm` reason & unconditional hatch SFX**
  - **Root Cause:** `ColonyRosterCard.tsx:40` and `ColonyDetailPane.tsx:54` hardcode `/ 500` instead of `getColonyEvolveMinCount(colony.realm_index ?? 0)`; `InsectsTab.tsx:285` gives no disabled reason for `Evolve Swarm`; `beasts/route.tsx:450` returns `void` from `onColonyOp`, causing `InsectsTab.tsx:142-149` to play `beast_tame` even on refusal.
  - **Exact Files:** `v2/apps/web/src/ui/windows/beasts/{ColonyRosterCard.tsx:40,ColonyDetailPane.tsx:54,InsectsTab.tsx:142-149,285,route.tsx:450}`.
  - **Fix:** Scale progress bar against `getColonyEvolveMinCount(colony.realm_index ?? 0)`; show an inline disabled-reason chip under `Evolve Swarm`; and return `Promise<boolean>` from `onColonyOp` so `beast_tame` plays only when `ok === true`.

- **`W21-08-18` [P2] (U10 P2-06..P2-08, U03-P2-01 & U04-P2-05 handoffs) — Fix Beasts summary icons, dark brass KPI sockets, `<InlineSymbol>`/`<SpiritStoneAmount>`, glosses & empty-state void**
  - **Root Cause:** `beasts/route.tsx:282,298` uses `tp_than_hon.png` / `tp_can_cot.png` for `Feed Cores` / `Natal Bond` without dark brass KPI sockets; `BeastsTab.tsx:383` and `InsectsTab.tsx:419` render raw `✓`; `InsectsTab.tsx` formats bare `LT`; `BeastsTab.tsx:182-235` embeds unglossed Vietnamese terms; and `BeastsEmptyState.tsx:107-125` renders a `420px` blank `aria-hidden` void.
  - **Exact Files:** `v2/apps/web/src/ui/windows/beasts/{route.tsx:250-310,BeastsTab.tsx:182-235,383,InsectsTab.tsx:419,BeastsEmptyState.tsx:35,107-125}`.
  - **Fix:** Swap icons to `material_yeu_dan.png` and `badge_star_dao.png` inside dark brass KPI sockets; replace `✓` with `<InlineSymbol>` and adopt `<SpiritStoneAmount>` in `InsectsTab.tsx`; gloss `"Heart Demon (Tâm Ma)"` / `"Cultivation (Tu Vi)"`; and fill `BeastsEmptyState`'s blank void with a balanced companion acquisition guide.

#### Finish Check & Regression Test (`w21-08-char-inv-beasts`)
- Create `v2/apps/web/tests/wave21_char_inv_beasts.test.ts` verifying:
  1. Zero `"CharacterView"` / `"8-Phase"` / raw `title={data.person_id}` strings across `windows/character/`; `CharacterFateTab` renders `120 / 200 / 500 / 1000 / 2000` caps and non-red fill at 85% remaining lifespan.
  2. `CharacterOverviewTab` renders Breakthrough CTA when `seasonsLeft === 0`, no duplicate `L2`, localized `"y left"`, and `character/route.tsx` requires 2-step confirm for Observer View.
  3. `CharacterEquipmentTab` passes explicit `section` (`"alchemy"`, `"formation"`), `CharacterCombatTab` groups stats, and `LineageTreeCanvas` accepts node-width props (no inline `<style>` in Biography).
  4. `InventoryKindGrid` uses `useTooltipTrigger` + `inlineFallback`, `inventory/route.tsx` derives selection synchronously, `InventoryDetailPane` hides `CONTROLLED` on non-artifacts and disables `Learn Manual` when already equipped.
  5. `beasts/route.tsx` sums `item.qty` for `feedCoreCount`, uses `material_yeu_dan.png` / `badge_star_dao.png`, `ColonyRosterCard` normalizes against `getColonyEvolveMinCount`, roster cards expose keyboard `tabIndex={0}` + `role="button"`, and `onColonyOp` returns `Promise<boolean>`.
  6. Strict LF (`0` CR), `<= 600` LOC per file, zero raw `#hex`, zero raw `"✓"`, zero `any`.
- Run: `node --test v2/apps/web/tests/wave21_char_inv_beasts.test.ts v2/apps/web/tests/wave20_character_parity.test.ts v2/apps/web/tests/wave20_inv_beasts_parity.test.ts` and `pnpm --dir v2 --filter web typecheck`.

---

### Lane `w21-09-abode-craft` — Cave Abode, Refining / Alchemy & Talismans

#### Exact Writable Paths (Verified Existing on Disk)
- `v2/apps/web/src/ui/windows/abode/**`
- `v2/apps/web/src/ui/windows/refining/**`
- `v2/apps/web/src/ui/windows/talismans/**`
- `v2/apps/web/tests/wave21_abode_craft.test.ts` *(new test file)*

#### Canonical Items (`12`: `P0=1`, `P1=6`, `P2=5`)

- **`W21-09-01` [P0] (U11 P0-1) — Lock `Ignite Furnace` when 0 materials slotted or unaffordable, show blocking reason & add `Auto-Fill`**
  - **Root Cause:** `RefiningRecipesTab.tsx:388-413` enables `btn-refining-custom-forge` whenever `rec.known` even with `selectedMaterials.length === 0` or `!affordable`, printing `"Ready to forge Phi Kiếm (T1)."` while backend `refining_talisman_ops.rs:117-121` unconditionally rejects empty `material_ids`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/refining/{RefiningRecipesTab.tsx:388-413,RefiningForgePreviewPane.tsx:66}`.
  - **Fix:** Disable `btn-refining-custom-forge` when `busyCmd || !rec.known || selectedMaterials.length === 0 || !affordable`, render the exact blocking reason in the commit bar, and add an `Auto-Fill` button slotting the lowest-tier qualifying owned material(s).

- **`W21-09-02` [P1] (U11 P1-1, U04-P1-03/P2-04 handoff) — Fix `4.42x` aspect distortion & focal `objectPosition` on Abode hero & work banners**
  - **Root Cause:** `abode.css:15-31` locks `.ttd-abode-hero-box` to `height: 180px` across `1398px` (`7.85:1` vs `1536×864` `1.78:1` → `aspectDistortion: 4.42`), and `AbodeHeroSection.tsx:55` / `AbodeWorksSection.tsx:265` omit focal `objectPosition`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/abode/{abode.css:15-31,AbodeHeroSection.tsx:55,AbodeWorksSection.tsx:265}`.
  - **Fix:** Reframe the Abode hero band so the artwork container stays `<= 2.0x` natural aspect (`<= 3.5:1`, e.g., `~580px × 216px` landscape plate paired beside the Abode KPI/status summary block) with explicit horizon-safe `objectPosition: "50% 36%"`, and set explicit `objectPosition` on `AbodeWorksSection` plates.

- **`W21-09-03` [P1] (U11 P1-2) — Sync `T1–T5` Forge Tier pills with base list & Live Forge Preview**
  - **Root Cause:** `RefiningRecipesTab.tsx:151,218-246` and `RefiningForgePreviewPane.tsx:62-66` keep showing stale `T1` fee/odds/badge after selecting `T2`–`T5`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/refining/{RefiningRecipesTab.tsx:151,218-246,RefiningForgePreviewPane.tsx:62-66,refining_logic.ts}`.
  - **Fix:** Derive tier-scaled kiln fee, structural value requirement, and estimated success delta in `refining_logic.ts` (matching `tier_value_scales`) whenever `selectedTier !== rec.tier` and sync both the base list and preview pane to `selectedTier`.

- **`W21-09-04` [P1] (U11 P1-3, P2-1) — Upgrade Refining Alchemy table & eliminate lower Forge parchment voids**
  - **Root Cause:** `RefiningRecipesTab.tsx:444-525` renders Alchemy as a bare 5-col table with zero herb ingredients/owned counts, pill effects, or yield; `:231` caps the Forge base list at `maxHeight: 350` (~220px void); `RefiningForgePreviewPane.tsx:226` (`marginTop: "auto"`) creates a ~140px void above the commit bar.
  - **Exact Files:** `v2/apps/web/src/ui/windows/refining/{RefiningRecipesTab.tsx:231,444-525,RefiningForgePreviewPane.tsx:226,refining_helpers.ts}`.
  - **Fix:** Enrich Alchemy rows with required herb icons/owned counts + pill effect/yield summaries (consuming Tier-B fields when present); replace `maxHeight: 350` with `flex: 1; minHeight: 350`; and fill the right Forge pane with Material Affinity / Structural Value / Fuel Breakdown cards above the commit bar.

- **`W21-09-05` [P1] (U11 P1-4) — Fix `TalismanDrawCanvas` Cinnabar Brush Desk stroke persistence & ritual honesty**
  - **Root Cause:** `TalismanDrawCanvas.tsx:116-230` wipes player strokes on `ResizeObserver` (`paintPaperGuide()`), renders a barely visible `opacity: 0.18` `watermark_bagua.png`, and implies gameplay math on untracked strokes.
  - **Exact File:** `v2/apps/web/src/ui/windows/talismans/TalismanDrawCanvas.tsx:116-230`.
  - **Fix:** Persist normalized `[0..1]` stroke polylines in a ref and redraw after every resize; raise `watermark_bagua.png` opacity to `0.28`; label clearly as an optional ceremonial focus trace and stamp a brief cinnabar seal visual on inscription.

- **`W21-09-06` [P1] (U11 P1-5) — Surface quantitative `DRAW PREVIEW` metrics in Talismans**
  - **Root Cause:** `TalismanDrawCanvas.tsx` `DRAW PREVIEW` withholds numeric ink cost, success %, expected yield, XP gain, and `Phù Đạo` skill header.
  - **Exact Files:** `v2/apps/web/src/ui/windows/talismans/{TalismanDrawCanvas.tsx,route.tsx,talisman_logic.ts,talisman_helpers.ts}`.
  - **Fix:** Compute and render tier-based ink stone cost (`<SpiritStoneAmount>`), yield range, skill minimum (`pattern.min_level`), and estimated success/XP preview from pattern metadata + `crafting_talismans.json` (preferring Tier-B DTO values when present).

- **`W21-09-07` [P1] (U11 P1-6, P1-7) — Promote Abode `Home` & `Works` above the 1080p fold, fix fake tab bar & restore Abode metrics**
  - **Root Cause:** `abode/route.tsx:171-177` highlights `Spirit Field` as a fake tab over stacked panels; `Home` is clipped at the 1080p bottom behind locked `Monument`; `AbodeHeroSection.tsx:108-127`, `AbodePlotsSection.tsx:156-260,388-441`, and `AbodeWorksSection.tsx:102-112` omit rent/season, herb growth/quality, Plant Plan projections, and work effects.
  - **Exact Files:** `v2/apps/web/src/ui/windows/abode/{route.tsx:171-177,AbodeHeroSection.tsx:108-182,AbodePlotsSection.tsx:156-260,388-441,AbodeWorksSection.tsx:102-112,abode_helpers.ts}`.
  - **Fix:** Place `Home · Residence & Grounds` and `Works / Build a Work` above the 1080p fold and demote locked `Monument` to the bottom; wire `IntersectionObserver` scroll-spy (or true tab switching) on the nav bar; and surface rent/season, plot growth/remaining duration, Plant Plan projections, and localized work effect summaries (from static definitions + Tier-B fields when present).

- **`W21-09-08` [P2] (U11 P2-2) — Remove duplicate selectors & label `TalismanSealControlBar` dropdowns**
  - **Root Cause:** `RefiningRecipesTab.tsx:177-194` duplicates the base list with `<select> Phi Kiếm`; `TalismanDrawCanvas.tsx:307-360` duplicates pattern cards and `Draw Tier` pills with `<select>`s; `TalismanSealControlBar.tsx:95-136` renders 3 unlabeled dropdowns with no Golden Core+ prerequisite hint.
  - **Exact Files:** `v2/apps/web/src/ui/windows/refining/RefiningRecipesTab.tsx:177-194`, `v2/apps/web/src/ui/windows/talismans/{TalismanDrawCanvas.tsx:307-360,TalismanSealControlBar.tsx:95-136}`.
  - **Fix:** Remove the duplicate `<select>` controls in both Refining and Talismans; add visible `<label>` headers and a Golden Core+ (`realm_index >= 2`) prerequisite badge on `TalismanSealControlBar`.

- **`W21-09-09` [P2] (U11 P2-3) — Mute disabled Phù Bảo toggles & replace ambiguous `"1s"` with `"1 season"`**
  - **Root Cause:** `talismans/route.tsx:293-341` keeps `ttd-v1-tab-active` lit when disabled (`!hasSlottedPhuBao`); `TalismanDrawCanvas.tsx:562` and `TalismanArsenalTab.tsx:170` write `(1s)` which reads as 1 second.
  - **Exact Files:** `v2/apps/web/src/ui/windows/talismans/{route.tsx:293-341,TalismanDrawCanvas.tsx:562,TalismanArsenalTab.tsx:170}`.
  - **Fix:** Gate `ttd-v1-tab-active` on `hasSlottedPhuBao && flag`; attach `useTooltipTrigger` explaining Blind Auto-Arm & Safety Latch; replace `(1s)` with `(1 season)` / `(1 quý)` / `(1季)`.

- **`W21-09-10` [P2] (U11 P2-4, P2-6) — Fix Abode tile regex, `Plant Seed` sizing, `T1..T1` range, neutral element pill & `use_kind: "combat"` mismatch**
  - **Root Cause:** `AbodeHeaderActions.tsx:101` uses `/^[1-9]\d*,[1-9]\d*$/` (rejecting `0` / negatives); `Plant Seed` stretches across the column; `abode_helpers.ts:119` breaks Title Case (`Build a work`) and `:93` leaves unused `ABODE_MONUMENT_URL`; `TalismanPatternListPane.tsx` prints `T1..T1` and omits a pill for neutral `Kim Cương Phù`; `TalismanArsenalTab.tsx:397` contradicts `refining_logic.ts:42-55` on `use_kind === "combat"`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/abode/{AbodeHeaderActions.tsx:101,AbodePlotsSection.tsx,abode_helpers.ts:93,119}`, `v2/apps/web/src/ui/windows/talismans/{TalismanPatternListPane.tsx,TalismanArsenalTab.tsx:397}`, `v2/apps/web/src/ui/windows/refining/refining_logic.ts:42-55`.
  - **Fix:** Align `validTile` to `/^-?\d+,-?\d+$/`; size `Plant Seed` with `ttd-btn-compact`; fix `"Build a Work"` Title Case and delete unused `ABODE_MONUMENT_URL`; collapse `T1..T1` → `T1`; add `"Neutral"` pill when `pattern.element === ""`; and align `use_kind` combat-slottable filtering cleanly.

- **`W21-09-11` [P2] (U11 P2-5, U03-P1-02/P2-01 handoff) — Replace raw Unicode glyphs with `<InlineSymbol>`, adopt `<SpiritStoneAmount>`, fill missing `zh` & wire `Ctrl+F`**
  - **Root Cause:** Telemetry flagged `emojiHits: ["✓"]` on `win_refining_default`, plus raw `✓`/`✦`/`✕`/`−` across 5 files; ~97 `uiText` calls omit `zh`; `AbodePlotsSection.tsx:156` hardcodes English `Plot {n}`; element chips lack EN glosses; and `talismans/route.tsx:414` advertises `(Ctrl+F)` with no handler.
  - **Exact Files:** `v2/apps/web/src/ui/windows/refining/{RefiningItemsTab.tsx:97,RefiningKilnAndNamedTab.tsx:229,348,RefiningRecipesTab.tsx:347,route.tsx}`, `v2/apps/web/src/ui/windows/talismans/{TalismanArsenalTab.tsx:355,TalismanSealControlBar.tsx:158,TalismanPatternListPane.tsx:194,route.tsx:414}`, `v2/apps/web/src/ui/windows/abode/{AbodePlotsSection.tsx:156,AbodeWorksSection.tsx:120}`.
  - **Fix:** Replace all raw dingbats with `<InlineSymbol>` and adopt `<SpiritStoneAmount>` for fees/costs; fill missing `zh` args across all 3 folders; localize `Plot {n}`; add EN glosses on element chips; and wire local `Ctrl+F` search focus in `talismans/route.tsx` and `refining/route.tsx`.

- **`W21-09-12` [P2] (U02 Hover Coverage + Decode Hygiene) — Wire `useTooltipTrigger`, `warmImageUrls` & `decoding="sync"` across Abode, Refining & Talismans**
  - **Root Cause:** Crafting recipe rows, material chips, abode works, and talisman patterns lack rich hover/focus tooltips and icon predecode hooks.
  - **Exact Files:** `v2/apps/web/src/ui/windows/{abode,refining,talismans}/**`.
  - **Fix:** Wire `useTooltipTrigger` with inline fallbacks onto Abode works/plots, Refining recipes/materials/items, and Talisman patterns/seals; call `warmImageUrls` on mount and set `decoding="sync"` on `<=48px` icon sockets.

#### Finish Check & Regression Test (`w21-09-abode-craft`)
- Create `v2/apps/web/tests/wave21_abode_craft.test.ts` verifying:
  1. `btn-refining-custom-forge` is disabled when `selectedMaterials.length === 0` or `!affordable`, never prints `"Ready to forge"` with 0 materials, and renders `Auto-Fill`.
  2. Switching `selectedTier` to `T2`–`T5` updates previewed tier badge and scaled fee/odds.
  3. `AbodeHeaderActions` accepts `"0,12"` and `"-3,4"`, `abode.css` hero plate avoids `>2.0x` aspect distortion, and `ABODE_MONUMENT_URL` is removed.
  4. `TalismanDrawCanvas` preserves strokes across resize, `TalismanSealControlBar` renders visible labels, disabled Phù Bảo toggles omit `ttd-v1-tab-active`, zero `(1s)` strings remain, and `T1..T1` collapses to `T1`.
  5. Zero raw `✓`/`✦`/`✕`, zero 2-arg `uiText` calls missing `zh`, `Ctrl+F` wired in `talismans` & `refining`, strict LF (`0` CR), `<= 600` LOC per file, zero raw `#hex`, zero `any`.
- Run: `node --test v2/apps/web/tests/wave21_abode_craft.test.ts v2/apps/web/tests/wave20_abode_craft_parity.test.ts` and `pnpm --dir v2 --filter web typecheck`.

---

### Lane `w21-10-sect-market-barter` — Sect (Rogue & Member), Local Market & Barter

#### Exact Writable Paths (Verified Existing on Disk)
- `v2/apps/web/src/ui/windows/sect/**`
- `v2/apps/web/src/ui/windows/market/**`
- `v2/apps/web/src/ui/windows/barter/**`
- `v2/apps/web/tests/wave21_sect_market_barter.test.ts` *(new test file)*

#### Canonical Items (`12`: `P0=0`, `P1=7`, `P2=5`)

- **`W21-10-01` [P1] (U12 P1-1, U04-P2-04 handoff) — Eliminate cold-load black art/icon boxes in Sect & Market & tune `SectGreatList` `objectPosition`**
  - **Root Cause:** `SectGreatList.tsx:177-186` and `MarketListPane.tsx:266-277` mount bare `<img>` elements over dark lacquer troughs with no `warmImageUrls`, no `decoding="sync"`, no `onError` fallback, and no explicit `objectPosition` on `SectGreatList.tsx:181`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/sect/SectGreatList.tsx:177-186`, `v2/apps/web/src/ui/windows/market/MarketListPane.tsx:266-277`.
  - **Fix:** Call `warmImageUrls` on mount for visible Great Sect seat plates and Market icons, set `decoding="sync"` on small icon sockets, add explicit `objectPosition: "50% 38%"` on seat paintings, and add `onError` parchment/emblem fallbacks.

- **`W21-10-02` [P1] (U12 P1-2) — Fix Barter Tier-1 default landing view (hide Tier-2 footer & dead Search; show itemized Tier-1 goods)**
  - **Root Cause:** Neutral encounters (`attitude < 10`) open `activeTab === "tier1"`, where `barter/route.tsx:311-320` leaves a dead Search box, `:388` mounts Tier-2 `<BarterPartnerPanel>` showing contradictory `"Requires Warm regard (10+)"`, and `BarterFooterBar.tsx:41-171` renders only a blind `T1 Qty [- 1 +]` stub.
  - **Exact Files:** `v2/apps/web/src/ui/windows/barter/{route.tsx:311-320,388,BarterFooterBar.tsx:41-171,barter_partner_panel.tsx}`.
  - **Fix:** Mount `<BarterPartnerPanel>` strictly when `activeTab === "tier2"`; wire Search to filter itemized Tier-1 rows (or hide Search when unitemized); and upgrade `BarterTier1Pane` (`BarterFooterBar.tsx`) to display partner/player Tier-1 items with icons, unit prices, and subtotal preview before committing `barter_tier1`.

- **`W21-10-03` [P1] (U12 P1-3) — Restore Sect detail/member hero banner, Rank/Contribution/Standing strip & roster search/sort/headers**
  - **Root Cause:** When `!isRogueOverview`, `sect/route.tsx:309-468` omits the seat painting hero banner, drops member Rank / Contribution / Standing pills (despite gating `SectTreasuryShop.tsx:332-475` and `SectActionDialogs.tsx:168-174` on them), and renders an unsearchable, unsortable `210px` roster with no headers or zebra striping (`sect/route.tsx:206-255,453-463`).
  - **Exact Files:** `v2/apps/web/src/ui/windows/sect/{route.tsx:206-255,309-468,SectTreasuryShop.tsx:332-475,SectActionDialogs.tsx:168-174}`.
  - **Fix:** Render a compact `~128px` framed seat banner (`aspectDistortion <= 2.0`, explicit `objectPosition`) + alignment badge when `!isRogueOverview`; show member `Rank · Contribution · Standing` pills in header & `Treasury & Works` + current-vs-required numbers in gate tooltips; add `Ctrl+F` search, sort selector (`Realm`, `Contribution`, `Name`), column headers, zebra hover tint, and taller flex height (`minHeight: 280px`) to the virtualized roster.

- **`W21-10-04` [P1] (U12 P1-4) — Wire `itemCard` dossier into `<MarketDetailPane>` & differentiate Market Buy tier icons**
  - **Root Cause:** `market/route.tsx:464-476` never passes `itemCard` to `<MarketDetailPane>`, so `ItemCardView` (`MarketDetailPane.tsx:369`) never renders on Buy; generic pill tiers share one identical green bowl icon.
  - **Exact Files:** `v2/apps/web/src/ui/windows/market/{route.tsx:464-476,MarketDetailPane.tsx:369,MarketListPane.tsx,market_class_map.ts}`.
  - **Fix:** Pass `itemCard` into `<MarketDetailPane>` for showcase/named lots (and synthesized tier/stat card for bulk rows), and differentiate tier rows visually with distinct icons/tier corner pips. *(Paired with `W21-00-W05` for named shelf lots in `world_market.rs`.)*

- **`W21-10-05` [P1] (U12 P1-5) — Align Market Buy default auto-selection with rendered `MARKET_CATEGORY_ORDER`**
  - **Root Cause:** `market/route.tsx:266-284` picks `filteredListings[0]` from `sortDefaultMarketListings` (`Talismans (Tier 1)`), while `MarketListPane.tsx:235` renders `GEAR` and `PILLS` first, leaving the selected row off-screen on open.
  - **Exact Files:** `v2/apps/web/src/ui/windows/market/{route.tsx:266-284,MarketListPane.tsx:235}`.
  - **Fix:** Auto-select the first row in rendered `MARKET_CATEGORY_ORDER` + within-group sort order so `SELECTED` always matches the visible top row on open.

- **`W21-10-06` [P1] (U12 P1-6) — Show full multiplicative retail markup (`bm_fin × mg_buy`) inside Market Buy `(Breakdown)`**
  - **Root Cause:** `MarketDetailPane.tsx:194-205` shows only `Market index` and `Base value`, omitting `bm_fin = 1.5` × `mg_buy.market = 1.05` (`1.575×`) applied in `market_ops.rs:485-496`, creating an unexplained `8 × 2.44 ≠ 31` gap.
  - **Exact Files:** `v2/apps/web/src/ui/windows/market/{MarketDetailPane.tsx:194-205,market_helpers.ts}`.
  - **Fix:** Render the complete step chain (`Base value × Market index × Retail spread × Settlement margin = Unit Price`) using `<SpiritStoneAmount>` and painted trend `<InlineSymbol>` so every price reconciles visibly.

- **`W21-10-07` [P1] (U12 P1-7) — Fix `Sell Common T1 Surplus` to batch-sell all advertised unlocked stacks**
  - **Root Cause:** `MarketSellTab.tsx:249-281` advertises `N unlocked stack(s)` but its confirm handler only sells `t1SurplusItems[0]`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/market/{MarketSellTab.tsx:249-281,route.tsx}`.
  - **Fix:** Wire an async batch handler (`onSellSurplusBatch`) selling every listed `t1SurplusItems` stack sequentially (reporting `"Sold K of N stacks"` on partial stop) and previewing total estimated LT payout inside the confirm bar.

- **`W21-10-08` [P2] (U12 P2-1, U03-P2-01 handoff) — Label bare `[1,000]` stone-format toggle & adopt `<SpiritStoneAmount>` in Market & Barter**
  - **Root Cause:** `MarketHeaderBar.tsx:197-208` and `BarterHeaderBar.tsx:300-309` render `[icon] 1,000` beside `Purse: 30`, misreading as a 1,000 LT balance; currency rows mix bare `LT` with icons.
  - **Exact Files:** `v2/apps/web/src/ui/windows/market/{MarketHeaderBar.tsx:197-208,MarketDetailPane.tsx}`, `v2/apps/web/src/ui/windows/barter/{BarterHeaderBar.tsx:300-309,barter_partner_panel.tsx}`.
  - **Fix:** Label toggle as `Fmt: 1,000` / `Fmt: Graded` (localized) with `useTooltipTrigger` explanation, and standardize Spirit Stone prices with `<SpiritStoneAmount>`.

- **`W21-10-09` [P2] (U12 P2-2, P2-3, P2-4) — Add live counts + missing category pills, remove `> +150%` delta cap & show stock on Market Buy rows**
  - **Root Cause:** `MarketListPane.tsx:31-42` omits 4 `MARKET_CATEGORY_ORDER` groups and per-pill counts; `market_helpers.ts:465-483` suppresses delta badges when `absDelta > 1.5`; `MarketListPane.tsx:285-350` omits `stock`/`maxBuyQty` in rows.
  - **Exact Files:** `v2/apps/web/src/ui/windows/market/{MarketListPane.tsx:31-42,285-350,market_helpers.ts:465-483}`.
  - **Fix:** Add live `(n)` counts to category pills + include any non-empty group from `MARKET_CATEGORY_ORDER`; remove `<= 1.5` upper cap (using painted trend `<InlineSymbol>`); and display compact `×N` / pool stock on each row.

- **`W21-10-10` [P2] (U12 P2-5, U03-P2-04 handoff) — Fix Barter empty fairness meter (`0%`), disabled input/select cues, segmented `You Add` toggle & dark-on-dark tab icons**
  - **Root Cause:** `barter_helpers.ts:285` sets `balancePct = 50` when `totalVolume === 0`; `barter_partner_panel.tsx:177-227` lacks disabled input styling and applies `.ttd-v1-tab-active` to `You Add`; `BarterHeaderBar.tsx:200-221` keeps single-option `<select>` looking active and dims dark tab icons on dark lacquer.
  - **Exact Files:** `v2/apps/web/src/ui/windows/barter/{barter_helpers.ts:285,barter_partner_panel.tsx:177-227,BarterHeaderBar.tsx:200-221}`.
  - **Fix:** Return `balancePct = 0` when `totalVolume === 0`; style disabled boot `<input>` clearly and render a static partner plate when `partnerOptions.length <= 1`; style `You Add`/`They Add` as a segmented toggle; and brighten dark-on-dark Barter tab icon badges with subtle brass socket contrast.

- **`W21-10-11` [P2] (U12 P2-7, P2-8) — Fix Sect `"Income/s"` ambiguity, live `"Other sects here"`, 2-step politics confirms, modal Leave dialog & treasury icons**
  - **Root Cause:** `sect/route.tsx:365` prints `"Income/s"`; `SectRogueView.tsx:46,108-115` hardcodes `noneText`; `SectActionDialogs.tsx:266-399` fires high-stakes politics actions in 1 click without confirm; `:44-84` renders `SectLeaveConfirmDialog` inline without focus trap; `SectTreasuryShop.tsx:565` hardcodes `diagram_manual.png`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/sect/{route.tsx:365,SectRogueView.tsx:46,108-115,SectActionDialogs.tsx:44-84,266-399,SectTreasuryShop.tsx:565}`.
  - **Fix:** Rename `"Income/s"` → `"Income/season"`; populate `Other sects here` from live colocated sects; add 2-step confirm naming costs/penalties on `Challenge Head`, `Claim Succession`, `Rally Banner`, and `Petition Thiên Xu`; wrap `SectLeaveConfirmDialog` in `<RosewoodModalFrame>` with `useModalFocusTrap`; and resolve treasury icons via `resolveItemIcon`.

- **`W21-10-12` [P2] (U12 P2-6, U02-P1-01 handoff) — Add row hover feedback & `useTooltipTrigger` across Sect, Market & Barter**
  - **Root Cause:** Virtualized Sect roster rows, Market rows (`MARKET_LIST_ROW_STYLE`), and Barter rows (`BarterSideColumn.tsx:62-75`) have zero hover feedback or rich tooltips.
  - **Exact Files:** `v2/apps/web/src/ui/windows/{sect,market,barter}/**`.
  - **Fix:** Add crisp row hover highlight states and wire `useTooltipTrigger` across Sect great-sect/roster/treasury rows, Market Buy/Sell rows & `(Breakdown)`, and Barter item rows.

#### Finish Check & Regression Test (`w21-10-sect-market-barter`)
- Create `v2/apps/web/tests/wave21_sect_market_barter.test.ts` verifying:
  1. `barter/route.tsx` hides `<BarterPartnerPanel>` when `activeTab === "tier1"`; `computeBarterBootCalc` returns `balancePct === 0` when `totalVolume === 0`.
  2. `market/route.tsx` auto-selects the first row in `MARKET_CATEGORY_ORDER`, passes `itemCard` to `MarketDetailPane`, `(Breakdown)` renders full multiplicative chain, `market_helpers` retains delta badges for `absDelta > 1.5`, and `MarketSellTab` batch-sells all `t1SurplusItems`.
  3. `MarketHeaderBar` and `BarterHeaderBar` render labeled format toggles (not bare `"1,000"`).
  4. `sect/route.tsx` renders `"Income/season"` (never `"Income/s"`), member banner + Rank/Contribution/Standing strip + roster search/sort, `SectActionDialogs` requires 2-step confirm on `Challenge Head`/`Claim Succession`/`Rally Banner`, and `SectTreasuryShop` resolves icons via `resolveItemIcon`.
  5. Strict LF (`0` CR), `<= 600` LOC per file, zero raw `#hex`, zero `any`.
- Run: `node --test v2/apps/web/tests/wave21_sect_market_barter.test.ts v2/apps/web/tests/wave20_sect_market_barter_parity.test.ts` and `pnpm --dir v2 --filter web typecheck`.

---

### Lane `w21-11-econ-auction-wiki` — Economy, Auction House & Wiki (`F1` Dao Codex)

#### Exact Writable Paths (Verified Existing on Disk)
- `v2/apps/web/src/ui/windows/economy/**`
- `v2/apps/web/src/ui/windows/auction/**`
- `v2/apps/web/src/ui/windows/wiki/**`
- `v2/apps/web/tests/wave21_econ_auction_wiki.test.ts` *(new test file)*

#### Canonical Items (`11`: `P0=3`, `P1=5`, `P2=3`)

- **`W21-11-01` [P0] (U13 P0-01) — Fix Economy `Trade Goods` blank icons, all `"—"` prices/stock, dead `Specialties Only` & dev-leak copy**
  - **Root Cause:** `economy/route.tsx:86-98` queries only `spreads[0].market_id`, leaving missing goods as `"—"` with blank un-preloaded `32×32` icons in `10_economy.png`, permanently disabled `Specialties Only` (`EconomyGoodsLedger.tsx:125-138`), and leaked `"not yet emitted by EconomyDetailView."` (`EconomyGoodDossier.tsx:177`).
  - **Exact Files:** `v2/apps/web/src/ui/windows/economy/{route.tsx:86-98,EconomyGoodsLedger.tsx:125-138,236-242,EconomyGoodDossier.tsx:160-215}`.
  - **Fix:** Call `warmImageUrls` + `decoding="sync"` with `onError` fallback on all trade-good & category PNGs; aggregate live `market_detail` quotes across ALL active `data.spreads` markets in `economy/route.tsx` (cached per revision) to compute real cross-market price, total stock, and min–max regional spread per good; purge `"not yet emitted by EconomyDetailView"` (show clean `"No active regional listings this season"` when genuinely unstocked); and replace the permanently disabled `Specialties Only` button with a working `In Stock Only` / `High Scarcity` filter.

- **`W21-11-02` [P0] (U13 P0-02) — Fix illegal `30 LT` all-in auction bid on a `1,847 LT` reserve lot with no leader**
  - **Root Cause:** `auction_logic.ts:116-135` `computeEffectiveAuctionMinBid` ignores both `leaderId` and `reserveLt`, advertising an illegal `30 LT` bid on a `1,847 LT` reserve lot (`bidding.rs:414-429` rejects any opening bid below reserve and limits all-in to `!leader_id.is_empty() && current_bid < max_affordable < min_raise`); `AuctionBidConsole.tsx:62` mislabels `current_bid_lt === 0` as `"Next Min (+5%)"`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/auction/{auction_logic.ts:116-135,AuctionBidConsole.tsx:45-95,AuctionLiveFloor.tsx}`.
  - **Fix:** Update `computeEffectiveAuctionMinBid(defaultBid, currentBid, playerBalance, reserveLt, hasLeader)` to return `Math.max(minInt, Math.ceil(reserveLt ?? 0))` whenever `!hasLeader || (currentBid ?? 0) <= 0`, allowing all-in ONLY when `hasLeader && currentBid > 0 && balFloor > currentBid && balFloor < minInt`; disable bid CTAs with `"Requires ${reserve} LT reserve"` when unaffordable; and label `current_bid_lt === 0` as `"Opening Reserve"`.

- **`W21-11-03` [P0] (U13 P0-03) — Eliminate Wiki (`F1`) blank `"Entries (0)"` loading screen & per-turn 14-RPC invalidation**
  - **Root Cause:** `use_wiki_counts.ts:26-70` & `wiki/route.tsx:78-80` include turn `revision` in `cacheKey` (`${worldResetEpoch}:${revision}:${lang}`), firing 14 RPCs every turn for static `GameData` counts while flashing literal `Entries (0)` with zero loading skeletons (`20_wiki.png` sharpness `0.660`).
  - **Exact Files:** `v2/apps/web/src/ui/windows/wiki/{use_wiki_counts.ts:26-75,route.tsx:78-80,261-269,327-331,WikiSidebar.tsx}`.
  - **Fix:** Key `useWikiCounts` strictly on `${worldResetEpoch}:${lang}` (dropping `revision` so static counts survive turn ticks); show `"…"` + shimmer skeleton cards while initial load is in flight instead of literal `(0)`; and emit `data-wiki-ready="true"` once entries + counts paint (honored by `W21-03-02` probe readiness).

- **`W21-11-04` [P1] (U13 P1-01) — Add direct `Enter Session` button in `AuctionLiveBanner`, remove DTO dev-leak & label `"1,000"` button**
  - **Root Cause:** `AuctionLiveBanner.tsx:59-85` prompts players to enter without an `Enter` button while styling `"Open"` like a button; `AuctionLiveFloor.tsx:208-216` leaks `"not yet emitted on AuctionDetailView."`; `AuctionMetaBar.tsx:148-156` renders an unlabeled `"1,000"` button.
  - **Exact Files:** `v2/apps/web/src/ui/windows/auction/{AuctionLiveBanner.tsx:50-90,AuctionLiveFloor.tsx:200-221,AuctionMetaBar.tsx:145-160,route.tsx}`.
  - **Fix:** Add an inline **`Enter Session`** primary CTA inside `AuctionLiveBanner` when `session.status === "open" && !data.player_entered`; restyle `"Open"` as a non-button pill badge; replace the `"not yet emitted on AuctionDetailView"` dev-leak with clean waiting prose (or live bidders/log when Tier-B emits them); and label the stone-format toggle `Fmt: 1,000` / `Fmt: Graded`.

- **`W21-11-05` [P1] (U13 P1-02) — Fix Wiki `stripMarkup()` `[[key|shown]]` leaks, duplicated fact lines & mid-tag tooltip truncation**
  - **Root Cause:** `WikiEntryDetail.tsx:32-34` `stripMarkup()` fails to match `[[key|shown]]`, leaking raw brackets into subtitles and fact rows; `extractFactLines` duplicates `Key: Value` lines already rendered inside `<RichMarkupText>`; `wiki/route.tsx:419` slices raw `body_markup.slice(0, 180)`, risking mid-tag truncation.
  - **Exact Files:** `v2/apps/web/src/ui/windows/wiki/{WikiEntryDetail.tsx:30-60,180-208,route.tsx:415-425}`.
  - **Fix:** Unwrap `\[\[[^|\]]+\|([^\]]+)\]\]` → `$1` and `\[\[([^\]]+)\]\]` → `$1` inside `stripMarkup()`; stop duplicating `Key: Value` lines already displayed verbatim in the article body; and truncate hover tooltip previews on stripped plain text (or token-safe boundaries) using `useTooltipTrigger`. *(Inline `14–16px` entity icons in `RichMarkupText` land in `W21-03-04`.)*

- **`W21-11-06` [P1] (U13 P1-03) — Expose all 13 Wiki categories in chapter navigation & add `Artifacts` / `Traits` sub-category filter chips**
  - **Root Cause:** `WIKI_CHAPTER_TABS` (`wiki_art_maps.ts:75-84`) exposes only 8 tabs, hiding `Arts (668)`, `Effects (6,051)`, `Dao Nodes (8,066)`, `Dao Ways (301)`, and `Sects (50)` (88.5% of entries); `Artifacts (1,654)` lumps 7 item kinds with no filter chips.
  - **Exact Files:** `v2/apps/web/src/ui/windows/wiki/{WikiChapterTabs.tsx,wiki_art_maps.ts:75-84,wiki_helpers.ts:81-95,route.tsx:58-65}`.
  - **Fix:** Expose all 13 categories cleanly (e.g., compact `"More ▾"` / scrollable chapter strip synced with `WikiSidebar`), and add sub-category filter chips inside `Artifacts` (`All`, `Gear`, `Pills`, `Herbs`, `Materials`, `Talismans`, `Recipes`, `Treasures`) and `Traits`. *(Paired with `W21-00-W02` expanding `story_wiki.rs` to 21 guides & 11 ties.)*

- **`W21-11-07` [P1] (U13 P1-04) — Push intra-wiki card & category navigation onto `WindowHost` Back/Forward history**
  - **Root Cause:** `wiki/route.tsx:89-91,242-253,399` mutates local state without pushing to `WindowHost`, breaking `<` / `>`, `Alt+Left`/`Alt+Right`, and mouse `XBUTTON1`/`XBUTTON2`.
  - **Exact File:** `v2/apps/web/src/ui/windows/wiki/route.tsx:85-120,240-260,395-410`.
  - **Fix:** Route card clicks (`navigateToWindow("wiki", entry.slug, activeTab)`), category clicks (`navigateToWindow("wiki", "", tabId)`), and Index returns through `WindowHost` history and sync state from `props.subject` / `props.section`.

- **`W21-11-08` [P1] (U13 P1-05) — Fix Economy letterboxed SVGs, multi-bucket Conservation bar, `Snapshot` dev-leak & `Crafts` filter**
  - **Root Cause:** `economy/route.tsx:273-334` uses narrow `viewBox="0 0 360 ..."` inside an `880px` container (letterboxing both sides); Conservation bar shows only `Player: 0%` despite `sect_treasuries` & `spreads` existing; `EconomySubTabs.tsx:346-353` leaks `"not yet stored on EconomyDetailView."`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/economy/{route.tsx:270-340,EconomySubTabs.tsx:332-389,EconomyGoodsLedger.tsx,economy_helpers.ts}`.
  - **Fix:** Match SVG `viewBox` width (`760–820`) to container width; render multi-bucket Conservation bar (`Sect Treasuries` + `Market Pools` + `Private / NPC Purses` + `Player Purse`) from live `sect_treasuries` & `spreads`; replace the `"not yet stored on EconomyDetailView"` notice with clean `"Live Pool Liquidity Across Active Markets"` copy; and add a `Crafts` (`Herbs & Materials`) quick filter.

- **`W21-11-09` [P2] (U13 P2-01, U03-P1-02 handoff) — Replace Auction raw `"☆"` / `"✓"` / `"✦"` with `<InlineSymbol>` & disambiguate duplicate lots**
  - **Root Cause:** Telemetry records `9` `emojiHits` on `win_auction` (`☆` × 8, `✓` × 1) from `AuctionLotsManifest.tsx:229`, `AuctionMetaBar.tsx:113`, `AuctionLiveBanner.tsx:53`; identical-name lots (Lots 7 & 8 `Linh Không Giới`) look indistinguishable.
  - **Exact Files:** `v2/apps/web/src/ui/windows/auction/{AuctionLotsManifest.tsx:215-245,AuctionMetaBar.tsx:110-120,AuctionLiveBanner.tsx:50-60}`.
  - **Fix:** Replace `"☆"`, `"✓"`, and `"✦"` with painted `<InlineSymbol>` presets (`star_off`, `check_done`, `bullet_seal`); include lot index (`#7`, `#8`) + category/reserve disambiguators; and wire `useTooltipTrigger` onto lot rows.

- **`W21-11-10` [P2] (U13 P2-02) — Fix Wiki 3-column card awkward CJK wraps & add clamped title tooltips**
  - **Root Cause:** `wiki.css:231-260` & `wiki/route.tsx:416` strand orphaned CJK characters + closing parens on line 2 with silent 2-line clamping.
  - **Exact Files:** `v2/apps/web/src/ui/windows/wiki/{wiki.css:231-260,route.tsx:412-422}`.
  - **Fix:** Apply `overflow-wrap: break-word; word-break: keep-all;` + parenthetical nowrap grouping on bilingual suffixes, unify card height/padding, and wire `useTooltipTrigger` cleanly onto clamped card titles.

- **`W21-11-11` [P2] (U13 P2-03) — Fix Economy KPI wording (`"7 · 50"`, move `"Ledger Sealed"` off `"Your Market"`) & per-good regional table**
  - **Root Cause:** `EconomyKpiStrip.tsx:99-105,136` prints `"7 / 50"` and `"Your Market: 1.02x Sealed"`; `EconomyGoodDossier.tsx:184-213` renders static `spreads.slice(0, 5)` identical across all 53 goods.
  - **Exact Files:** `v2/apps/web/src/ui/windows/economy/{EconomyKpiStrip.tsx:95-145,EconomyGoodDossier.tsx:180-220}`.
  - **Fix:** Format as `"7 Markets · 50 Sects"`, move `"Ledger Balanced / Sealed"` onto the Money Supply KPI tile (off `"Your Market"`), render per-good regional prices from the multi-market quote map in `EconomyGoodDossier`, and wire `useTooltipTrigger` onto KPI tiles and good rows.

#### Finish Check & Regression Test (`w21-11-econ-auction-wiki`)
- Create `v2/apps/web/tests/wave21_econ_auction_wiki.test.ts` verifying:
  1. `computeEffectiveAuctionMinBid(1847, 0, 30, 1847, false)` returns `1847` (NEVER `30`), while active-leader all-in `computeEffectiveAuctionMinBid(105, 90, 95, 50, true)` returns `95`.
  2. `AuctionLiveBanner` renders `Enter Session` when `open && !player_entered`; zero `"not yet emitted"` / `"not yet stored"` strings across `economy/` & `auction/`; zero raw `"☆"` / `"✓"` / `"✦"` in `auction/`.
  3. `EconomyKpiStrip` avoids `"7 / 50"` and moves `"Sealed"` off `"Your Market"`; `economy/route.tsx` aggregates across all active markets with non-letterboxed SVG `viewBox`.
  4. `useWikiCounts` cache key omits `revision`; `stripMarkup("See [[elem_hoa|Fire]] now")` returns `"See Fire now"` (zero `[[...]]` leaks); tooltips never bisect `[[...]]`; card/tab clicks push to `WindowHost`.
  5. Strict LF (`0` CR), `<= 600` LOC per file, zero raw `#hex`, zero `any`.
- Run: `node --test v2/apps/web/tests/wave21_econ_auction_wiki.test.ts v2/apps/web/tests/wave20_econ_auction_wiki_parity.test.ts` and `pnpm --dir v2 --filter web typecheck`.

---

### Lane `w21-12-world-endgame` — Places, Provinces, Quests, News, Relationships, Character Finder, World Legends, Codex, Rankings, Tribulation & Succession

#### Exact Writable Paths (Verified Existing on Disk)
- `v2/apps/web/src/ui/overlays/PlacesPanelOverlay.tsx`
- `v2/apps/web/src/ui/overlays/PlacesLedgerList.tsx`
- `v2/apps/web/src/ui/overlays/places_discovery_section.tsx`
- `v2/apps/web/src/ui/overlays/world_static_atlas.ts`
- `v2/apps/web/src/ui/components/PlaceLandPlate.tsx`
- `v2/apps/web/src/ui/hud/ProvinceLedgerPanel.tsx`
- `v2/apps/web/src/ui/windows/provinces/**`
- `v2/apps/web/src/ui/windows/quests/**`
- `v2/apps/web/src/ui/windows/news/**`
- `v2/apps/web/src/ui/windows/relationships/**`
- `v2/apps/web/src/ui/windows/character_finder/**`
- `v2/apps/web/src/ui/windows/world_legends/**`
- `v2/apps/web/src/ui/windows/codex/**`
- `v2/apps/web/src/ui/windows/rankings/**`
- `v2/apps/web/src/ui/windows/tribulation/**`
- `v2/apps/web/src/ui/windows/succession/**`
- `v2/apps/web/tests/wave21_world_endgame.test.ts` *(new test file)*

#### Canonical Items (`17`: `P0=1`, `P1=11`, `P2=5`)

- **`W21-12-01` [P0] (U14 P0-1, P1-7) — Repair `Character Finder` dead filters, duplicate drama button, inert columns, native checkbox & colliding headers**
  - **Root Cause:** `traitFilter` (`character_finder/route.tsx:54`, `FinderHeader.tsx:109`) and `dramaOnly` (`:57`, `FinderHeader.tsx:135`) are unread while `FinderHeader.tsx:56` stacks a duplicate `In Active Drama` preset; `sortMode === "memories"` silently falls through to Rating sort (`route.tsx:257-260`); `FinderRow.tsx:121,124` hardcodes `"Quiet"` and `"—"` across all 5,001 rows; `route.tsx:312` renders an OS-blue `<input type="checkbox">` for `Living Only`; `FinderTableHeader.tsx:70,73` collides `AGE / SPAN` against `ARC / AMBITION`; and `FinderRow.tsx:53,118` shows only age with no lifespan.
  - **Exact Files:** `v2/apps/web/src/ui/windows/character_finder/{route.tsx:54-57,238-265,312,FinderHeader.tsx:50-145,FinderTableHeader.tsx:60-85,FinderRow.tsx:50-130,finder_helpers.ts:34}`.
  - **Fix:** Remove the duplicate `Active Drama` button, remove/hide unbacked `Any Trait` dropdown, `Sort: Memories`, and hardcoded `"Quiet"` / `"—"` columns (re-enabling cleanly only if Tier-B DTO adds them), relabel `free_agents` honestly as `"Rogue Cultivators"` (`sect_id === null`); replace `<input type="checkbox">` with `<CapsuleSwitch>`; rename `AGE / SPAN` → `AGE` with `12px` column spacing; and give reclaimed width to `NAME` / `SECT` / `LOCATION`.

- **`W21-12-02` [P1] (U14 P1-2, P2-3, U03-P2-04 & U02-P2-06 handoffs) — Surface `World News` above the fold on `All`, diversify Chronicle icons, raise `>= 14px` icon size & show all 6 tab counts**
  - **Root Cause:** On `All` page 1 (`news/route.tsx:146,228`), 20 `UNCOVERED CHRONICLES` rows push `WORLD NEWS (2757)` below the fold; `NewsRowCard.tsx:49,109` overrides every Chronicle emblem with identical `seal_jade.png` and uses sub-`14px` icons; `:178` omits counts on 4 of 6 tabs; `filterBySearch` (`:51-59`) only searches the active 20-row page.
  - **Exact Files:** `v2/apps/web/src/ui/windows/news/{route.tsx:35,51-59,133-185,228,NewsRowCard.tsx:45-135}`.
  - **Fix:** Cap the `All` page-1 Chronicles preview to the latest 3 items with `"View all ${chronTotal} Chronicles ›"` so `WORLD NEWS` renders immediately above the fold; keep `resolveNewsCategoryIcon(row.category)` as the card emblem and move `seal_jade.png` to a compact `14px` corner badge; raise all inline icons to `>= 14px`; wire `useTooltipTrigger` on chips; cache lightweight `limit: 1` counts for all 6 tabs; and pass server `query` if Tier-B adds it (otherwise expand search fetch to `limit: 100` with an honest scope badge).

- **`W21-12-03` [P1] (U14 P1-3, P2-2) — Stop broadcasting `Qi ×0.00` on unmeasured `Places` rows, unclip `PlaceLandPlate` & restore row metadata icons**
  - **Root Cause:** `world_static_atlas.ts:399-400` stamps `qi = 0.0` onto non-active rows (`05_places.png` shows `Qi ×0.00`); `PlacesPanelOverlay.tsx:398` caps collapsed detail at `152px`, clipping `PlaceLandPlate`'s Qi bar & KPI row; `PlacesLedgerList.tsx:329,361` omits inline metadata icons; `PlaceLandPlate.tsx:139` exposes raw `L51` ID; and `PlacesHereCard` duplicates `Open Market`.
  - **Exact Files:** `v2/apps/web/src/ui/overlays/{PlacesPanelOverlay.tsx:288,295,395-420,PlacesLedgerList.tsx:320-375,world_static_atlas.ts:395-408}`, `v2/apps/web/src/ui/components/PlaceLandPlate.tsx:125-150`.
  - **Fix:** Omit or display `"Qi —"` (never `Qi ×0.00`) when static `qiDensity <= 0` (paired with `W21-00-W04` in `host_dispatch.rs`); raise collapsed detail cap (`152px → 218px`) so `PlaceLandPlate` never clips; add `14px` `<InlineSymbol>` metadata icons in `PlacesLedgerList`; hide raw `L51` from `PlaceLandPlate.tsx:139` (keep on `data-place-id`); and deduplicate `Open Market` when `playerAtPlace`.

- **`W21-12-04` [P1] (U14 P1-4, U15 P1-01, U04-P2-04 handoff) — Eliminate cold-load blank icons/medals/portraits & add explicit `objectPosition` across Provinces, Relationships, Rankings, Legends & Codex**
  - **Root Cause:** `ProvinceOverviewTab.tsx:282` (`prov_pop.png`), `TieCard.tsx:289` (`badge_cat_duel.png`), `RankingsPodiumAndTable.tsx` (medals/portraits/5 realm icons), `world_legends/route.tsx`, and `CodexScrollRail.tsx` / `CodexBookPane.tsx` mount uncached `<img>` tags without `warmImageUrls`, `decoding="sync"`, or `onError` fallbacks; `Province*Tab`, `WorldLegendsTabs`, and `CodexTabs` omit explicit `objectPosition` on cover banners.
  - **Exact Files:** `v2/apps/web/src/ui/windows/provinces/{ProvinceOverviewTab.tsx:282,ProvincePlacesTab.tsx}`, `v2/apps/web/src/ui/windows/relationships/TieCard.tsx:196,289`, `v2/apps/web/src/ui/windows/rankings/{RankingsPodiumAndTable.tsx,route.tsx}`, `v2/apps/web/src/ui/windows/world_legends/{route.tsx,WorldLegendsTabs.tsx}`, `v2/apps/web/src/ui/windows/codex/{CodexScrollRail.tsx,CodexBookPane.tsx,CodexTabs.tsx}`.
  - **Fix:** Call `warmImageUrls` on mount + set `decoding="sync"` on `<=48px` sockets + `onError` monogram/emblem fallbacks; fix `TieCard.tsx:196` `objectFit: "fill"` → `"contain"`; and set explicit focal `objectPosition` on `Province*Tab`, `WorldLegendsTabs`, and `CodexTabs` cover plates.

- **`W21-12-05` [P1] (U14 P1-5, P2-5, U03-P1-02/P2-01 handoffs) — Fix `Provinces` single-row tab fit, `Works` double-active toggle bug, `infraPct` saturation, `Tax Base` icon & `ProvinceLedgerPanel` raw glyphs**
  - **Root Cause:** At `462px` width, `Modifiers` wraps alone onto row 2; `provinces/route.tsx:393,405,495` leaves two tabs (`Overview` + `Works`) `aria-selected="true"` and dumps `ProvinceWorksWing` into the main column on close; `ProvinceEconomyTab.tsx:27` clamps `infra * 20` to `100%` at `infra >= 5`; `ProvinceOverviewTab.tsx:282` pairs `Tax Base` with `prov_access.png`; `ProvinceWorksTab.tsx:431-433,475` omits KPI icons & `<SpiritStoneAmount>` and renders both `Open`/`Restrict Access` when `public_access` is omitted; `ProvinceLedgerPanel.tsx` uses raw Unicode glyphs.
  - **Exact Files:** `v2/apps/web/src/ui/windows/provinces/{route.tsx:192,385-420,490-505,ProvinceOverviewTab.tsx:230-290,ProvinceEconomyTab.tsx:25-90,ProvinceWorksTab.tsx:425-490}`, `v2/apps/web/src/ui/hud/ProvinceLedgerPanel.tsx`.
  - **Fix:** Compact province tab padding/gap (`padding: "3px 6px"`, `gap: 3px`) so all 5 tabs fit on 1 row at `462px`; decouple `worksWing.open` from `activeTab` so closing the wing never dumps it into the main column or double-selects tabs; normalize `infraPct` against a realistic scale (`Math.min(100, (infra / 2500) * 100)`); display Vietnamese province name in `ProvinceHeroBanner`; swap `Tax Base` icon to `res_linh_thach.png`; add KPI icons + `<SpiritStoneAmount>` in `ProvinceWorksTab` and gate `Open/Restrict Access` cleanly; and replace raw glyphs in `ProvinceLedgerPanel.tsx` with `<InlineSymbol>`.

- **`W21-12-06` [P1] (U14 P1-6, P2-5, U03-P2-04 handoff) — Fix `Quests` `Board [3/3]` ratio bug, `Active: 0 /3` spacing, fake `Permanent Cap` progressbar, `>= 14px` icons & empty-journal CTA**
  - **Root Cause:** `quests/route.tsx:237` divides `boardPostings.length` by `ACTIVE_CAP` (`Board [3/3]`); `quests.css:19` `gap: 4px` splits `Active: 0 /3`; `QuestSidebar.tsx:73,81` renders an empty `role="progressbar"` without `aria-valuenow`; `QuestCards.tsx` uses sub-`14px` icons; empty `Active Quest Journal` (`route.tsx:293`) has no quick-jump button.
  - **Exact Files:** `v2/apps/web/src/ui/windows/quests/{route.tsx:235-298,345-355,quests.css:15-75,QuestSidebar.tsx:65-90,QuestCards.tsx}`.
  - **Fix:** Render `Board [${boardPostings.length}]`; wrap `${activeQuests.length}/${ACTIVE_CAP}` in a zero-gap `<span>`; replace unbacked `Permanent Cap` with an honest `Active Cap` progressbar carrying `aria-valuenow` and `%` label; raise `QuestCards.tsx` icons to `>= 14px`; and add `"Open Quest Board (${boardPostings.length}) ›"` inside the empty journal card.

- **`W21-12-07` [P1] (U15 P1-02) — Fix `1.54:1` (`1.05:1` hover!) World Legends entity-link contrast failure**
  - **Root Cause:** `world_legends/route.tsx:177` lacks `.ttd-parchment-window`, so `.ttd-tooltip-link` on `#e3d4ae` parchment cards inherits dark-surface `--ttd-amber-wood` (`#e0a040`, `1.54:1`) and hover `--ttd-gold-text` (`#e8d9b5`, `1.05:1` — invisible on hover!).
  - **Exact Files:** `v2/apps/web/src/ui/windows/world_legends/{route.tsx:175-190,465-515,CenturySparkline.tsx:60-70,WorldLegendsTabs.tsx:50-55,160-470}`.
  - **Fix:** Wrap the parchment card ground in `className="ttd-parchment-window"` (and explicit `color: "var(--ttd-ink-link)"` on parchment entity links across `route.tsx`, `CenturySparkline.tsx`, and `WorldLegendsTabs.tsx`), restoring `6.69:1` crimson-ink legibility.

- **`W21-12-08` [P1] (U15 P1-03, U04-P1-03/P2-03 handoff) — Fix `TribulationHeroBanner` unreadable `2.07:1` subtitle & `2.04x` banner crop**
  - **Root Cause:** `TribulationHeroBanner.tsx:183` uses `var(--ttd-bone-muted)`, remapped inside `.ttd-parchment-window` (`rosewood.css:349`) to dark brown `#5e4733` over the dark storm scrim (`2.07:1`); and `tribulation_storm.png` (`960×220`) rendered at `1316×148` fails `aspectDistortion=2.04` and `ratio=0.73`.
  - **Exact File:** `v2/apps/web/src/ui/windows/tribulation/TribulationHeroBanner.tsx:65-205`.
  - **Fix:** Replace `var(--ttd-bone-muted)` inside the dark storm banner with un-remapped `var(--ttd-gold-text)` (`12.54:1` contrast), and adjust hero banner height/framing (`minHeight: 196px`, constrained backdrop width `<= 1120px`, focal `objectPosition`) so `aspectDistortion <= 1.6` and upscale ratio passes `>= 0.85`.

- **`W21-12-09` [P1] (U15 P1-04, P2-07) — Fix Tribulation 3+1 confirmation grid, `1060px`-stretched duplicate CTA & duplicated `prep_notes`**
  - **Root Cause:** `TribulationConfirmGrid.tsx:127` (`auto-fit, minmax(380px, 1fr)`) puts 3 cards on row 1 stranding Quadrant 4 alone; `TribulationFooterBar.tsx:63` omits `ttd-btn-compact` so `Confirm Attempt` stretches `1060px` wide while competing with Quadrant 3's crimson `Attempt Breakthrough` (`TribulationPrepControls.tsx:266`); `TribulationRewardsSection.tsx:148-159` duplicates `data.prep_notes`; and `Preparation Pills & Wards` cards (`:46-77`) omit owned counts.
  - **Exact Files:** `v2/apps/web/src/ui/windows/tribulation/{TribulationConfirmGrid.tsx:125-185,TribulationPrepControls.tsx:255-285,TribulationFooterBar.tsx:55-88,TribulationRewardsSection.tsx:45-165,route.tsx}`.
  - **Fix:** Lock `TribulationConfirmGrid` to explicit `repeat(2, minmax(0, 1fr))` on wide viewports; add `ttd-btn-compact` + `flex: "0 0 auto"; width: 216` on `Confirm Attempt`; consolidate to a single crimson commit CTA with armed lethal-confirm anchored in the footer; remove duplicate `prep_notes` from `TribulationRewardsSection`; and display owned/ready counts + destination tooltips on all 4 `Preparation Pills & Wards` cards.

- **`W21-12-10` [P1] (U15 P1-05, P2-06, U04-P2-02 handoff) — Restore `Succession` ceremonial weight, wrap heir portraits in `realmApertureInsetStyle` & fix living-mode copy**
  - **Root Cause:** Collapsing `LineageTreeCanvas` when `heirs.length === 0` (`succession/route.tsx:377,389`) and confining `watermark_bagua.png` to `180×180` (`SuccessionEpitaphPlaque.tsx:55`) leaves ~45% of `v19_succession.png` empty (`sharpness=0.739`, `MAD=36.31`); `succession/route.tsx:346` points living `!postDeath` players to hidden `End this playthrough`; `SuccessionActionBar.tsx:196,204` leaves unexplained disabled buttons; and `SuccessionHeirGrid.tsx:203-218` omits `realmApertureInsetStyle`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/succession/{route.tsx:335-415,SuccessionEpitaphPlaque.tsx:45-95,SuccessionActionBar.tsx:190-265,SuccessionHeirGrid.tsx:200-270}`.
  - **Fix:** Add a centered full-hall `watermark_bagua.png` (`opacity: 0.06`, `420×420`); default-open Lineage Tree + Legacy/Epitaph summary & rebirth path preview cards even when `heirs.length === 0`; show accurate living-mode guidance when `!postDeath`; hide `Default Heir` when `heirs.length === 0`; wrap heir portraits in `realmApertureInsetStyle`; and attach `useTooltipTrigger` explanations to every disabled CTA.

- **`W21-12-11` [P1] (U15 P1-06, P2-03, U04-P1-03 handoff) — Fix World Legends `4.37x` banner crop, stub chronicles & dead tabs 2–4 search/sort/era/pagination**
  - **Root Cause:** `world_legends/route.tsx:282` (`height: 76`) and `WorldLegendsTabs.tsx:428` (`height: 64`) crop `observer_chronicle_header.png` (`960×260`) by ~77% (`aspectDistortion=4.37`); `world_legends_helpers.ts:212-223` produces bare `"Notable Cultivator"` stubs duplicating the person's name; and `route.tsx:143-154,361-440,525-571` renders search/sort/era/pager on `wars`/`dynasties`/`artifacts` without passing them into `WorldLegendsTabs.tsx`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/world_legends/{route.tsx:140-160,275-295,360-445,520-575,WorldLegendsTabs.tsx,world_legends_helpers.ts:200-240}`.
  - **Fix:** Reframe header banners (`height: 156px` within centered `<= 1040px` / `height: 124px` on tabs, explicit `objectPosition`, keeping `aspectDistortion <= 2.0`); enrich `buildWorldChronicleEntries` copy (drop name duplication between headline & link); and wire `searchFold`, `sortOrder`, `eraFilter`, `pageStart`, and filtered `totalCount` into `LegendsWarsTab`, `LegendsDynastiesTab`, and `LegendsRelicsTab`.

- **`W21-12-12` [P1] (U14 P1-1, U15 P2-2 — window-local safety) — Ensure full-width search/jump inputs across Finder, Places, Provinces, Codex & World Legends**
  - **Root Cause:** `<UncontrolledTextInput className="ttd-input" />` collapses to ~160px inside flex wrappers (`FinderHeader.tsx:69`, `PlacesPanelOverlay.tsx`, `provinces/route.tsx`, `codex/route.tsx:250`, `world_legends/route.tsx:368`), truncating placeholders.
  - **Exact Files:** `v2/apps/web/src/ui/windows/character_finder/FinderHeader.tsx:65-80`, `v2/apps/web/src/ui/overlays/PlacesPanelOverlay.tsx`, `v2/apps/web/src/ui/windows/provinces/route.tsx`, `v2/apps/web/src/ui/windows/codex/route.tsx:245-260`, `v2/apps/web/src/ui/windows/world_legends/route.tsx:362-378`.
  - **Fix:** Pass `style={{ width: "100%", boxSizing: "border-box" }}` (or `flex: 1`) on all 5 `<UncontrolledTextInput>` calls/wrappers (reinforcing `w21-01`'s global `.ttd-input` fix).

- **`W21-12-13` [P2] (U15 P2-01, U02-P2-06 handoff) — Wire `useTooltipTrigger` across Rankings, World Legends, Codex, Tribulation, Succession, Places, Quests, Relationships & Finder**
  - **Root Cause:** Zero rich hover/focus tooltip triggers exist across the 5 endgame windows plus `PlacesLedgerList`, `QuestCards`, and `FinderRow`; `TieCard.tsx:184` lacks keyboard focus/`Q`/`F2`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/{rankings,world_legends,codex,tribulation,succession,quests,relationships,character_finder}/**`, `v2/apps/web/src/ui/overlays/PlacesLedgerList.tsx`.
  - **Fix:** Wire `useTooltipTrigger` (from `w21-02`) with structured inline fallbacks across Ranking rows/deltas, Codex entries/pills, World Legends chronicle/relic cards, Tribulation boss/wards/rewards, Succession heirs/heirlooms, Places rows, Quest cards, TieCards, and Finder rows.

- **`W21-12-14` [P2] (U15 P2-04, U03-P1-02 handoff) — Widen `Rankings` `STAGE` column, localize `"Vấn Đỉnh Bảng"` & retire raw Unicode glyphs**
  - **Root Cause:** `RankingsPodiumAndTable.tsx:30` fixes `STAGE` at `150px` (clipping `"Deity Transformation · ..."`); `rankings/route.tsx:287` hardcodes `"Vấn Đỉnh Bảng"` in EN chrome and uses raw Unicode delta glyphs.
  - **Exact Files:** `v2/apps/web/src/ui/windows/rankings/{RankingsPodiumAndTable.tsx:30,route.tsx:287}`.
  - **Fix:** Widen `STAGE` in `RANKINGS_GRID_COLUMNS` to `minmax(195px, 1.1fr)`, localize the tab to `en: "Apex Board"`, `vi: "Vấn Đỉnh Bảng"`, `zh: "问鼎榜"`, and replace raw Unicode trend arrows with `<InlineSymbol>`.

- **`W21-12-15` [P2] (U15 P2-05) — Virtualize `CodexBookPane` & `rankings/route.tsx` with `<VirtualList>` & fix `Past Lives [0/0]`**
  - **Root Cause:** `CodexBookPane.tsx:162,186` and `rankings/route.tsx:388,410` use raw `.map()`, mounting 2,014 / 500 DOM nodes at once; `codex/route.tsx:157-159` prints `Past Lives [0/0]`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/codex/{CodexBookPane.tsx:160-210,route.tsx:155-162}`, `v2/apps/web/src/ui/windows/rankings/route.tsx:385-430`.
  - **Fix:** Wire `<VirtualList>` in both `CodexBookPane` and `rankings/route.tsx`, and render `Past Lives [${count}]` without `/0`.

- **`W21-12-16` [P2] (U14 P2-4) — Polish `Relationships` empty collapsible sections, single-tie layout & header spacing**
  - **Root Cause:** `relationships/route.tsx:154,219,241` leaves empty sections (`PINNED (0)`, `FEUDS (0)`, `MET, NO TIE (0)`) expanded consuming ~55% height and leaves 50% blank space on 1-tie categories; `RelationshipsHeader.tsx:129` crowds `1 of 1` against `Sort: Kind`.
  - **Exact Files:** `v2/apps/web/src/ui/windows/relationships/{route.tsx:150-255,RelationshipsHeader.tsx:120-145}`.
  - **Fix:** Auto-collapse empty sections behind clickable toggle headers (retaining `(0)` badges), use 1-col layout when a section holds 1 tie, and add `marginRight: 10` before `Sort:`.

- **`W21-12-17` [P2] (U14 P2-6) — Add `decoding="async"` on `FinderRow` virtualized portraits**
  - **Root Cause:** `FinderRow.tsx` mounts ~24 portraits during rapid `VirtualList` scrolling across 5,001 rows without `decoding="async"`.
  - **Exact File:** `v2/apps/web/src/ui/windows/character_finder/FinderRow.tsx`.
  - **Fix:** Add `loading="lazy" decoding="async"` on portrait thumbnails inside `FinderRow.tsx`.

#### Finish Check & Regression Test (`w21-12-world-endgame`)
- Create `v2/apps/web/tests/wave21_world_endgame.test.ts` verifying:
  1. `CharacterFinder` has zero duplicate drama buttons, zero raw `<input type="checkbox">`, zero hardcoded `"Quiet"` / `"—"` columns, and clean `AGE` column spacing.
  2. `News` caps `All` page-1 Chronicles preview (`<= 5`), keeps per-category emblem icons on Chronicles, uses `>= 14px` icons, and shows tab counts.
  3. `Places` omits `Qi ×0.00` on unmeasured static rows, `PlaceLandPlate` hides raw `L51` text, and collapsed detail cap fits `PlaceLandPlate` (`>= 210px`).
  4. `Provinces` never marks two tabs `aria-selected="true"` simultaneously, `infraPct` does not saturate at `infra = 10`, and `Tax Base` does not use `prov_access.png`.
  5. `Quests` renders `Board [3]` (not `[3/3]`), no `0 /3` gap split, valid `aria-valuenow` on progressbar, and empty-journal Board CTA.
  6. `WorldLegends` parchment cards sit inside `.ttd-parchment-window`, banner aspect distortion `<= 2.0`, and tabs 2–4 receive `searchFold`/`sortOrder`/`pageStart`.
  7. `TribulationHeroBanner` uses `--ttd-gold-text` (never `--ttd-bone-muted`), `TribulationConfirmGrid` uses `repeat(2, minmax(0, 1fr))`, `Confirm Attempt` has `ttd-btn-compact`, and `prep_notes` renders once.
  8. `Succession` opens Lineage Tree by default, wraps heir portraits in `realmApertureInsetStyle`, never points living `!postDeath` players to hidden `End this playthrough`, and hides `Default Heir` when `heirs.length === 0`.
  9. `CodexBookPane` and `rankings/route.tsx` import `<VirtualList>`; `Rankings` widens `STAGE` (`>= 195px`) and localizes `"Apex Board"` in EN; `TieCard` uses `objectFit: "contain"`.
  10. Strict LF (`0` CR), `<= 600` LOC per file, zero raw `#hex`, zero `any`.
- Run: `node --test v2/apps/web/tests/wave21_world_endgame.test.ts v2/apps/web/tests/wave20_places_prov_social_parity.test.ts v2/apps/web/tests/wave20_legends_trib_obs_parity.test.ts` and `pnpm --dir v2 --filter web typecheck`.

---

## 4. Rust View Handoff (`w21-00-rust-ui`) — Strictly Disjoint & ZERO Breaking `sim-api` Wire Changes

Reconciled against `PLAN_PART1_CORE.md` (which owns `host_views.rs`, `views/tooltips.rs`, and `views/world_map_w13_tests.rs`). Part 2 adds ONLY **5 strictly disjoint** `sim-session` files in Tier A (plus a 1-line `cong_phap` note on Part 1's `W21-00-04` in `tooltips.rs`):

### Tier A — Zero-`sim-api` Fixes (`v2/crates/sim-session/src/**` ONLY — Zero Wire / TS Codegen Changes)

| ID | Sev | Source | Exact Rust File & Lines | Root Cause & Exact Fix |
|---|---|---|---|---|
| **`W21-00-W01`** | P1 | U10 P1-02 | `v2/crates/sim-session/src/views/character_inventory.rs:294-298` | `stat_labels` formats raw internal keys (`format!("{}: {:+.2}", line.stat, line.value)`) and silently truncates `.take(6)`. **Fix:** Format human-readable localized stat labels + units (`+12%`, `+50 HP`) and append `"+N more"` when `lines.len() > 6`. Zero `sim-api` change. |
| **`W21-00-W02`** | P1 | U13 P1-03 | `v2/crates/sim-session/src/views/story_wiki.rs:146-147,520-585` | Hardcodes `tie: 6` and `guide: 4` one-sentence plain-text stubs instead of v1's 11 ties and 21 guides (`V1_GUIDE_ART_PATHS` already sits ready in `wiki_art_maps.ts`). **Fix:** Populate all 11 localized ties and 21 localized guides with `[[entity|shown]]` cross-references matching v1 `wiki_window.gd` and update `wiki_category_counts`. Zero `sim-api` change. |
| **`W21-00-W03`** | P1 | U14 P0-1 | `v2/crates/sim-session/src/views/observer_god.rs:141-145` | `build_character_finder_for` matches `folded_query` ONLY against `p.name` and `id_str`, failing `FinderHeader`'s `"Search name, sect, or place..."`. **Fix:** Also fold-match `sect_name(db, p.sect_id.as_deref())` and visible `place_name(db, visible_loc)`. Zero `sim-api` change. |
| **`W21-00-W04`** | P1 | U14 P1-3 | `v2/crates/sim-session/src/host_dispatch.rs:210-217` | `ProvinceRow.qi` returns `0.0` whenever `seat_place` lacks `qi.land_density`/`density`, stamping `Qi ×0.00` onto `Places` static rows. **Fix:** Fall back to the mean/max positive `qi.land_density`/`density` across visible `prov.places` before defaulting to `0.0`. Zero `sim-api` change. |
| **`W21-00-W05`** | P1 | U12 P1-4, U13 P0-01 | `v2/crates/sim-session/src/views/world_market.rs:383-434,579-620` | Verify named/showcase lot emission on active markets so `MarketDetail.showcase_lots` carries named local artifacts/manuals/pills (`MarketDetailPane` displays real `ItemCardView`) and per-good pool quotes remain accurate for Economy multi-market aggregation. Zero `sim-api` change. |

*(Cross-reference to Part 1 `W21-00-04` in `v2/crates/sim-session/src/views/tooltips.rs:88-260,585-628`: when adding live `db.items` lookup for `item:i*`, also check `cong_phap` templates so hovering equipped/bag manuals never returns `"Details unavailable"`.)*

### Tier B — Optional Strictly-Additive (`#[serde(default)]` / `#[ts(optional = nullable)]`) DTO Enrichments
*Execute ONLY if the coordinator approves additive optional fields in `v2/crates/sim-api/src/**` + `@ttd/bridge-types` rebuild (ZERO breaking changes). All 6 Part 2 web lanes render cleanly with zero dev-leaks even if Tier B is deferred.*

1. **`ItemCardDto`** (`v2/crates/sim-api/src/view_character.rs:227-310` + `views/character_inventory.rs`): optional `description`, `known`, `layers`, `granted_arts` (U10 P1-02/P1-03).
2. **`BeastsDetailView` / `BeastDto` / `InsectColonyDto`** (`v2/crates/sim-api/src/view_craft_abode.rs:409-466` + `views/craft_abode_beasts.rs`): optional `beast_cap`, `colony_cap`, `taming_level`, `taming_xp`, `pen_level`, `seasonal_upkeep_lt`, `mount_speed_pct`, and per-beast `atk`/`def`/`hp`/`element`/`upkeep_lt` (U10 P1-05/P1-06).
3. **`AbodeDetailView` / `RefiningDetailView` / `TalismanDetailView`** (`v2/crates/sim-api/src/view_craft_abode.rs:22-406` + `views/craft_abode{,_workshop,_talisman}.rs`): optional `rent_per_season`, `growth_rate_per_yr`, `quality`, `effect_summary`, `ingredients`, `skill_level`, `xp`, `ink_cost_lt`, `success_rate`, `xp_gain` (U11 P1-3/P1-5/P1-7).
4. **`AuctionDetailView`** (`v2/crates/sim-api/src/view_craft_abode.rs:146-185` + `views/craft_abode_auction.rs`): optional `bidders` and `bid_log` projected from `auc.live_state` (U13 P1-01).
5. **`ViewReq::NewsFeed` & `NewsView`** (`v2/crates/sim-api/src/view.rs:136-143`, `view_story.rs:84-96` + `views/story_news.rs`): optional `#[serde(default)] query: Option<String>` and `category_counts: BTreeMap<String, u32>` (U14 P1-2/P2-3).
6. **`ViewReq::CharacterFinder` & `CharacterFinderRowDto`** (`v2/crates/sim-api/src/view.rs`, `view_observer_god.rs` + `views/observer_god.rs`): optional `trait_filter`, `drama_only`, `lifespan_max`, `arc_label`, `memories_count` (U14 P0-1/P1-7).

#### Rust Handoff Finish Check (`w21-00-rust-ui`)
- `cargo test -p sim-session --manifest-path v2/Cargo.toml` passes with assertions covering `character_inventory` localized `stat_labels`, `story_wiki` `tie == 11` / `guide == 21`, `observer_god` sect+place folded search, `host_dispatch` non-zero fallback Qi, and `world_market` showcase lots; `git diff v2/crates/sim-api` remains empty for Tier A.

---

## 5. Global Stage S3 Execution & Wave-Closing Gate Checklist

1. **Zero-Collision Verification:** Cross-checked against `PLAN_PART1_CORE.md` — **0 overlapping writable files across all 13 Wave 21 lanes (`w21-00`..`w21-12`)**.
2. **Code Hygiene:** Strict LF (`0` CR), `<= 600` LOC (TS/TSX) / `<= 780` LOC (Rust), zero raw `#hex` outside `src/theme/**`, zero `any`, zero `three` imports in `src/ui/**`, zero raw Unicode dingbats (`✓`, `☆`, `✦`, `✕`, `○`, `▲`), complete `en`/`vi`/`zh_CN` localization.
3. **Final Verification Gate (post-S3 merge):**
   - `pnpm --dir v2 --filter web typecheck && pnpm --dir v2 --filter web build`
   - `node --test v2/apps/web/tests/wave21_*.test.ts v2/apps/web/tests/wave20_*.test.ts`
   - `python -I v2/tools/qa/ui_visual_fidelity_audit.py --url http://127.0.0.1:4175/ --run-probe --mode gate` confirming 0 blank icon sockets, 0 misfired captures, 0 aspect-distortion > 2.0, 0 console/page errors, and 0 emoji hits.
