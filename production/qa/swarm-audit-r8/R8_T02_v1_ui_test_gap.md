UI_INVENTORY: TOTAL_SKIP_GODOT_UI=141 SKIP_GODOT_ONLY_OR_SUPERSEDED=57 MIGRATE_UI_CONTRACT=84 TARGET_FILES=22

# Wave 15 Frontend UI Contract Test-Gap Inventory (`R8_T02`)

## 1. Executive Summary & Exact Accounting

A complete, file-by-file read-only audit was conducted across all **141** `SKIP_GODOT_UI` v1 GdUnit4 test suites (`1,357` `func test_*` cases, `84,291` LOC) from `production/qa/swarm-audit-r8/R8_T01_v1_test_gap.md` Section 3.3 against:
- The frozen v1 oracle suites under `C:\Users\xphuo\IdeaProjects\my-game-oracle\tests\**` (all 141 files parsed at `func test_*` & assertion granularity).
- The live v2 frontend & desktop verification suites under `v2/apps/web/tests/**` (`56` files), `v2/apps/web/scripts/**` (`8` files, including `EscRouter` `40,960`-row truth table, `TooltipChain`, `L10n`/Audio units, WASM parity), and `v2/apps/desktop/scripts/**` (`test-desktop-persistence.mjs`).
- The live v2 frontend implementation tree (`v2/apps/web/src/**`) and all `6` planned Wave 15 M4 test files locked in `production/qa/swarm-audit-r8/consolidated/M4_render_audio_ui.md` (`wave15_7a_map.test.ts`, `wave15_7b_vfx_audio.test.ts`, `wave15_8a_shell_overlays.test.ts`, `wave15_8a_settings_hotkeys.test.ts`, `wave15_8b_windows_core.test.ts`, `wave15_8c_windows_world.test.ts`).

| Classification Bucket | v1 Suites | Share | v1 Tests | v1 LOC | Summary |
|---|---:|---:|---:|---:|---|
| `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only Infra) | **27** | 19.1% | 196 | 15,232 | C++17 `world_core`/`NativeDaoDoTree` GDExtension parity, `data.bin`/SoA/`S8FastCache`, `NOTIFICATION_PREDELETE`, DebugTerminal/stdin/`DebugConsole`, `--rating-worker`, GDScript static greps, parked LLM |
| `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded in v2) | **30** | 21.3% | 305 | 16,689 | `EscRouter` 40,960 truth table, `TooltipChain`/`TooltipLayer`, `WindowHost`/`FullScreenHost`, 5-bus Web Audio/Music/Ambience/SFX, Fight/Map/Dao-Do WebGL & GLSL suites, L6 24-route×9-overlay×2-res×3-locale matrix, IME/PO runtime, and Godot-only `Control`/Tween theme helpers |
| **Subtotal `SKIP_GODOT_ONLY_OR_SUPERSEDED` (`Y`)** | **57** | **40.4%** | **501** | **31,921** | **Every superseded row cites exact verified v2 coverage file(s)** |
| **`MIGRATE_UI_CONTRACT` (`Z`)** | **84** | **59.6%** | **856** | **52,370** | **Engine-agnostic UI behavioral, UI↔Sim wire, domain-window parity, God Mode/Observer/Agency/Arcs, Charts/Lineage, Save UI hardening, UI Scale rule & 8-season multi-turn soak -> `22` disjoint v2 files (`19` `node --test` + `3` `playwright`)** |
| **TOTAL (`Y + Z == 141`)** | **141** | **100.0%** | **1,357** | **84,291** | **100% exact accounting (0 omitted, 0 duplicated, 0 overlaps)** |

### Top 8 Verified Frontend UI Blind Spots in Live v2 (Direct Static Cross-Probe)

Static symbol cross-probing across all `56` files in `v2/apps/web/tests/**` + `v2/apps/web/scripts/**` + `v2/apps/desktop/scripts/**` confirmed **zero** live v2 test coverage for:
1. **Multi-Turn Live UI Soak (`U21`)**: `advanceSeason = 0`, `btn-next-season = 0` across every `.spec.ts` file under `v2/apps/web/tests/` — zero Playwright specs advance even 1 season through the live UI, let alone 8 seasons (2 full years) resolving Event/Mercy/Perk/WayGlimpse modals.
2. **UI Scale Rule & Responsive Drawer Widths (`U20`)**: `--ttd-ui-scale = 0`, `applyDisplayPrefsToDocument = 0`, `computePanelDrawerWidthPx = 0` — `wave5_l6_matrix.spec.ts` runs at `100%` scale only, which is why Wave 14's `<main data-theme="rosewood">` `--ttd-ui-scale: 1` reset (`RC15-8A-P1-01`) passed all prior tests.
3. **Observer Shortcuts, NPC Agency Traveler Persistence, Pause Banner & Journal (`U07`, `U22`)**: `usesObserverTravelerSlot = 0`, `selectActiveTravelerScope = 0`, `withUpdatedTravelerScope = 0`, `SeasonPauseBanner = 0`, `ObserverJournalOverlay = 0` — zero tests verify Observer hotkey arbitration (`Ctrl+L` vs `L`), per-mode traveler filter persistence, or 720p/1080p Observer HUD bounding-rect non-overlap.
4. **God Mode Presets, Emergent Arcs & Strategic Lenses v2 (`U06`)**: `STORYTELLER_PRESETS = 0`, `emergent = 0`, `live_dramas = 0`, `titans_relics = 0`, `world_legends_helpers = 0` — zero tests verify Storyteller dial clamps, Mortal fog-of-war arc redaction, `sect_realms` neighbor graph-coloring, or CB `dE76 >= 26` separation.
5. **Historical Ledger Charts & 3-Generation Lineage Tree (`U08`)**: `historical_chart_helpers = 0`, `HistoricalChartCanvas = 0`, `buildLineageGraph = 0`, `LineageTreeCanvas = 0` — zero unit tests cover signed-log10 scaling, unique Y ticks, linear year X ticks, or blood/`su_mon` lineage graph construction.
6. **HUD Readouts, Turn Controller, Onboarding, Focus Comparison & Save Disambiguation (`U02`, `U03`)**: `formatLifespanLeft = 0`, `formatStoneCount = 0`, `formatDateLong = 0`, `TurnControls = 0`, `OnboardingHintBanner = 0`, `nextFreeSlotId = 0`, `panel_styles / formatLt = 0`.
7. **Core Domain Window Helpers & Cards (`U09`–`U19`)**: `character_helpers = 0`, `CharacterOverviewTab = 0`, `BuildPreflightStrip = 0`, `ItemCardView = 0`, `filterInventoryItems = 0`, `abode_helpers = 0`, `FightLogDrawer = 0`, `computeAutoPaceMult = 0`, `buildFeedArrowPath = 0`, `TRADE_GOODS_CATALOG = 0`, `computeArbitrageSummary = 0`, `auction_helpers = 0`, `Quests = 0`, `codex_helpers = 0`, `resolveDeepLinkCategory = 0`, `PlaceLandPlate = 0`.
8. **Portrait, Place, Great Project, Element & Tie Asset Resolvers (`U05`, `U04`)**: `resolveCharacterPortraitUrl = 0`, `REALM_FRAME_APERTURES = 0`, `resolvePlaceArt = 0`, `resolveElementIcon = 0`, `resolveTieIcon = 0`, `resolveGreatProjectArt = 0`, and zero banned-OS-emoji scan over `v2/apps/web/src/ui/**`.

## 2. Wave 15 Frontend UI Migration Blueprint (`U01`..`U22` — Strictly File-Disjoint, All `<= 600` LOC)

All **84** `MIGRATE_UI_CONTRACT` v1 suites are partitioned into **22** strictly file-disjoint v2 test files (**19** pure `node --test` `.test.ts` files + **3** focused Playwright `.spec.ts` files). Every target path has **ZERO overlap** with any existing file in `v2/apps/web/tests/**` and **ZERO overlap** with any planned Wave 15 M4 test file (`wave15_7a_map.test.ts`, `wave15_7b_vfx_audio.test.ts`, `wave15_8a_shell_overlays.test.ts`, `wave15_8a_settings_hotkeys.test.ts`, `wave15_8b_windows_core.test.ts`, `wave15_8c_windows_world.test.ts`). Every file is capped strictly at **`<= 600` LOC** with pure LF (`0` CR bytes).

| Cluster | Target v2 Test File | Runner | Priority | v1 Suites | v1 Tests | Est. LOC | Focus Domain |
|---|---|---|---|---:|---:|---:|---|
| **`U01`** | `v2/apps/web/tests/v1_migrated_ui_action_router_and_wire.test.ts` | `node --test` | P0 (Core Wire) | 4 | 41 | ~540 | UI↔Sim Action Router, Registry Wiring, Lenses/Seclusion Turn Wiring & Reset Regressions |
| **`U02`** | `v2/apps/web/tests/v1_migrated_ui_save_and_menu_hardening.test.ts` | `node --test` | P0 (Save Integrity) | 3 | 44 | ~540 | Save UI Hardening, Rolling Autosave Ring, GameMenu & Title/Settings Contracts |
| **`U03`** | `v2/apps/web/tests/v1_migrated_ui_hud_turn_and_guidance.test.ts` | `node --test` | P0 (Core HUD Loop) | 6 | 59 | ~550 | HUD Readouts, Turn Controller, Alerts, Toasts, Outliner, Onboarding & Focus Comparison |
| **`U04`** | `v2/apps/web/tests/v1_migrated_ui_l10n_format_and_glyphs.test.ts` | `node --test` | P1 (L10n & Hygiene) | 5 | 30 | ~500 | Locale Formatting, Spirit Stone Decomposition, PO Gloss/Hygiene & Zero-Banned-Emoji Gate |
| **`U05`** | `v2/apps/web/tests/v1_migrated_ui_assets_portraits_icons.test.ts` | `node --test` | P1 (Asset Integrity) | 7 | 52 | ~560 | Assets, Fixed-Cast & Generic Portraits, 21 Authored Beasts, 25 Materials, Item/Status/GP Icons & 301-Way Medallions |
| **`U06`** | `v2/apps/web/tests/v1_migrated_ui_god_mode_and_arcs.test.ts` | `node --test` | P0 (Grand-Sim v2) | 4 | 28 | ~560 | God Mode v2, 10 Story Seeds, 4 Storyteller Presets, Emergent Arcs & Observer World Pulse/Lenses |
| **`U07`** | `v2/apps/web/tests/v1_migrated_ui_observer_shortcuts_and_agency.test.ts` | `node --test` | P0 (Observer UX) | 3 | 33 | ~540 | Observer Shortcuts, NPC Agency Traveler Filters, Pause Banner & Cycle 15 Observer Polish |
| **`U08`** | `v2/apps/web/tests/v1_migrated_ui_ledger_charts_and_lineage.test.ts` | `node --test` | P1 (Charts & Lineage) | 2 | 37 | ~520 | Historical Ledger Charts, 3-Gen Lineage Tree, Biography v2 & Cycle 4 Observer Auto-Pause Polish |
| **`U09`** | `v2/apps/web/tests/v1_migrated_ui_character_and_buildcraft.test.ts` | `node --test` | P0 (Core Character UI) | 6 | 73 | ~550 | Character Window, 36-Verb Interact Tab, Build Preflight Strip, Buildcraft Views & Perk Picker |
| **`U10`** | `v2/apps/web/tests/v1_migrated_ui_inventory_and_item_cards.test.ts` | `node --test` | P1 (Items & Cards) | 3 | 42 | ~500 | Inventory Window Ordering/Filtering & PoE2-Style ItemCardView + Provenance Lore Escaping |
| **`U11`** | `v2/apps/web/tests/v1_migrated_ui_abode_refining_talismans.test.ts` | `node --test` | P1 (Craft & Workshops) | 5 | 44 | ~550 | Abode Screen, Refining 4-Tab Workbench & Talismans Screen/Touchpoints UI Contracts |
| **`U12`** | `v2/apps/web/tests/v1_migrated_ui_beasts_and_tribulation.test.ts` | `node --test` | P1 (Companions & Endgame) | 3 | 30 | ~500 | Beasts Window, Companion Material Picker & Tribulation Screen UI Contracts |
| **`U13`** | `v2/apps/web/tests/v1_migrated_ui_dao_do_and_ways.test.ts` | `node --test` | P1 (Build Tree UI) | 4 | 44 | ~540 | Đạo Đồ Planning, Search/Filters, Cluster Mastery Popover, Side Trees & 301-Way Graph Contracts |
| **`U14`** | `v2/apps/web/tests/v1_migrated_ui_fight_log_and_autopsy.test.ts` | `node --test` | P1 (Combat Readability) | 4 | 66 | ~550 | Fight Log Attribution/Folding, 2-Tab Autopsy, Auto-Pace, Foreseen War Room Secrecy & Formation Board |
| **`U15`** | `v2/apps/web/tests/v1_migrated_ui_market_and_economy.test.ts` | `node --test` | P1 (Economy UI) | 4 | 23 | ~520 | Market Window, T1 Surplus Bulk-Sell Safety, Economy 36 Trade Goods & Trade-Good Cutout Views |
| **`U16`** | `v2/apps/web/tests/v1_migrated_ui_barter_and_auction.test.ts` | `node --test` | P1 (Trade & Auction) | 3 | 19 | ~500 | Barter Tier-1/Tier-2 Workflows & Auction House Live Stage / Skip-to-Starred State Machine |
| **`U17`** | `v2/apps/web/tests/v1_migrated_ui_sect_quests_social_parity.test.ts` | `node --test` | P0 (Domain Parity) | 5 | 55 | ~550 | Domain Windows Parity: Sect, Quests, News, Relationships & Event/Mercy Contracts |
| **`U18`** | `v2/apps/web/tests/v1_migrated_ui_codex_rankings_wiki_finder.test.ts` | `node --test` | P1 (Meta & Directory UI) | 5 | 57 | ~550 | Codex 10 Books, Achievements Tab/Eligibility, Succession Escrow, Rankings, Wiki & Character Finder |
| **`U19`** | `v2/apps/web/tests/v1_migrated_ui_places_provinces_projects.test.ts` | `node --test` | P1 (World & Places UI) | 5 | 65 | ~540 | Places Panel, Province Window, Great Projects Windows (7 F5 States), TextPanel & Map Context Actions |
| **`U20`** | `v2/apps/web/tests/v1_migrated_ui_scale_and_responsive.spec.ts` | `playwright` | P0 (Scale & A11y E2E) | 1 | 8 | ~420 | UI Scale Rule (75%..150%), CSS Cascade Inheritance & Responsive 720p/1080p/1440p Layout Containment |
| **`U21`** | `v2/apps/web/tests/v1_migrated_ui_multiturn_soak.spec.ts` | `playwright` | P0 (Live Turn Soak E2E) | 1 | 3 | ~480 | 8-Season (2-Year) Live WASM Multi-Turn UI Soak & Live Locale-Switch Sim-Hash Invariance |
| **`U22`** | `v2/apps/web/tests/v1_migrated_ui_observer_e2e.spec.ts` | `playwright` | P0 (Observer/God E2E) | 1 | 3 | ~520 | Grand-Sim v2 Observer Mode & God Mode End-to-End Browser Flow (Shortcuts, Zero-Overlap Layout, Lenses & Meddle) |
| **Total** | **`22` target files (19 Node + 3 Playwright)** | — | — | **84** | **856** | **~11,580** | **All `<= 600` LOC/file, 0 overlaps** |

### `U01` — `v2/apps/web/tests/v1_migrated_ui_action_router_and_wire.test.ts` (`node --test`, est. `~540` LOC `<= 600`)
- **Focus**: UI↔Sim Action Router, Registry Wiring, Lenses/Seclusion Turn Wiring & Reset Regressions (P0 (Core Wire))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (4 files, 41 v1 tests / 3,043 v1 LOC)**:
  - `unit/ui/ui_action_router_wiring_test.gd` (5T, 448L)
  - `unit/ui/ui_map_lenses_and_seclusion_test.gd` (12T, 660L)
  - `unit/ui/ui_map_lenses_and_turn_wiring_test.gd` (6T, 728L)
  - `unit/ui/ui_layout_and_reset_regressions_test.gd` (18T, 1207L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/shell/window_registry.ts`
  - `v2/apps/web/src/ui/shell/overlay_registry.ts`
  - `v2/apps/web/src/ui/components/window_runtime.ts`
  - `v2/apps/web/src/ui/components/window_runtime_helpers.ts`
  - `v2/apps/web/src/ui/shell/session_ops.ts`
  - `v2/apps/web/src/ui/shell/shared_session.ts`
  - `v2/apps/web/src/client/port_protocol_helpers.ts`
  - `v2/apps/web/src/ui/shell/shell_host_helpers.ts`
  - `v2/apps/web/src/ui/components/window_cache.ts`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify every registered window route (`24` kinds) and overlay (`9` IDs) resolves cleanly and maps every canonical domain command (`attempt_breakthrough` w/ `burn_life`, `set_retreat_wake_prefs`, `abode_op`, `world_misc_op` discovery/scavenge/belt/preset/reorder, `set_cong_phap_slot`, `dao_allocate_plan`, `interact_npc`, `retire_peacefully`) through `makeWindowEnvelope` / `executeSessionCommand` with zero unrecognized ops.
  - Verify `formatUserCommandError` prefers localized `.po` / `USER_ERROR_FALLBACKS` `text_key` messages across `en`/`vi`/`zh_CN`/`en_PSEUDO`, strips raw error codes outside dev mode, and handles every Wave C2/C3b/W15 domain refusal code cleanly.
  - Verify `resetWindowRuntimeState` / `clearAllWindowRuntimeCaches` (`BUG-0029`, `BUG-0031`) wipes cached views, tooltips, pending subjects, and bumps `worldResetEpoch` cleanly across world swaps (`isWorldReplaceCommand` including `retire_peacefully` / `end_playthrough`).
  - Verify `FrontendBlock` typed persistence for First Steps (`elapsed_seasons < 12`), seclusion/retreat wake prefs, travel posture (`safest`/`normal`/`fastest`), and `qi_danger` strategic lens switching.
  - Verify historical UI hardening regressions: incomplete-DTO tolerance in Sect/Rankings (`BUG-0048`), short combat `row.values[]` bounds guard (`BUG-0049`), and Talisman toast preserving active search input (`BUG-0050`).
- **Gap closed**: v2 currently has 0 end-to-end wire contract tests proving every domain action op, `FrontendBlock` seclusion/First-Steps key, and `BUG-0029..0050` reset/incomplete-DTO guard stays synced across `window_runtime`, `session_ops`, and `port_protocol_helpers`.

### `U02` — `v2/apps/web/tests/v1_migrated_ui_save_and_menu_hardening.test.ts` (`node --test`, est. `~540` LOC `<= 600`)
- **Focus**: Save UI Hardening, Rolling Autosave Ring, GameMenu & Title/Settings Contracts (P0 (Save Integrity))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (3 files, 44 v1 tests / 1,842 v1 LOC)**:
  - `unit/ui/save_ui_hardening_test.gd` (19T, 894L)
  - `unit/ui/ui_game_menu_test.gd` (20T, 456L)
  - `unit/ui/ui_title_screen_and_settings_test.gd` (5T, 492L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/overlays/game_menu_storage.ts`
  - `v2/apps/web/src/ui/settings/settings_helpers.ts`
  - `v2/apps/web/src/l10n/text_norm.ts`
  - `v2/apps/web/src/ui/overlays/storyteller_presets.ts`
  - `v2/apps/web/src/ui/overlays/GameMenuOverlay.tsx`
  - `v2/apps/web/src/ui/overlays/TitleNewGameModal.tsx`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `safeSlotStem` + `isWindowsReserved` block all Windows DOS device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1..9`, `LPT1..9`, case-insensitive & extension-stripped) and enforce the `64`-byte UTF-8 slot cap without splitting multi-byte Vietnamese/CJK codepoints.
  - Verify `nextFreeSlotId` (`0` existing v2 tests!) disambiguates case-insensitive manual slot collisions cleanly and `isAutosaveSlotId` protects manual slots from rolling autosave ring (`autosave_1..3` / `autosave_*`) rotation.
  - Verify OPFS/memory save-slot hardening: failed metadata write preserves prior slot bytes (never destroys an existing save), `deleteOpfsSlot` propagates real storage errors, ended-life slots are read-only, and save-and-quit cancels quit & releases busy on primary write failure.
  - Verify `FrontendBlock` typed load guards & malformed-value fallbacks (`ADR-0007`), `sanitizePersistedSettings` & `mergePersistedSettings` range clamping (`audio 0..100`, `tooltip_*`, `ui_scale 75..150`, `window_mode`), and display/VSync persistence defaults.
  - Verify `GameMenuOverlay` 6-button order, confirm-in-place arming for Quit/Load/Delete/Overwrite, fight-mode settings-only variant, and `TitleNewGameModal` One-Life/Continue/Observer/gender/`Tự Định` customizer round-trip & sessionless unblocking.
- **Gap closed**: Cross-probe showed `nextFreeSlotId: 0` and only partial `game_menu_storage` coverage; DOS-device rejection, 64-byte UTF-8 slot capping, rolling autosave manual-slot protection, and Title/GameMenu arm-confirm state transitions are not comprehensively tested in v2.

### `U03` — `v2/apps/web/tests/v1_migrated_ui_hud_turn_and_guidance.test.ts` (`node --test`, est. `~550` LOC `<= 600`)
- **Focus**: HUD Readouts, Turn Controller, Alerts, Toasts, Outliner, Onboarding & Focus Comparison (P0 (Core HUD Loop))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (6 files, 59 v1 tests / 1,815 v1 LOC)**:
  - `integration/ui/guidance_ui_and_determinism_test.gd` (8T, 452L)
  - `unit/ui/audio_toast_and_turn_feel_test.gd` (6T, 418L)
  - `unit/ui/ui_turn_controller_test.gd` (16T, 353L)
  - `unit/ui/ui_outliner_test.gd` (10T, 153L)
  - `unit/ui/ui_focus_comparison_test.gd` (7T, 304L)
  - `unit/ui/ui_hud_readouts_test.gd` (12T, 135L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/hud/hud_format.ts`
  - `v2/apps/web/src/ui/overlays/hud_overlays_helpers.ts`
  - `v2/apps/web/src/ui/shell/app_shell_helpers.ts`
  - `v2/apps/web/src/ui/shell/shared_session.ts`
  - `v2/apps/web/src/ui/shell/session_ops.ts`
  - `v2/apps/web/src/ui/shell/ui_windows_config.ts`
  - `v2/apps/web/src/ui/hud/AlertRow.tsx`
  - `v2/apps/web/src/ui/hud/ToastStack.tsx`
  - `v2/apps/web/src/ui/hud/OnboardingHintBanner.tsx`
  - `v2/apps/web/src/ui/turn/TurnControls.tsx`
  - `v2/apps/web/src/ui/outliner/OutlinerPanel.tsx`
  - `v2/apps/web/src/ui/components/FocusComparison.tsx`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `hud_format.ts` (`formatLifespanLeft`, `formatStoneCount`, `formatDateLong`, `seasonIconUrl`, `turnFocusLabel`, `parseRealmCurves` all currently `0` tests!): cultivation share clamped `[0, 100]` with `req <= 0 -> 100%` and floor rounding, lifespan exact `0.10` warn / `0.03` or `<= 5y` urgent boundaries & never negative, thousands grouping across `en`/`vi`/`zh_CN`/`en_PSEUDO`.
  - Verify `buildHudAlerts` full blocking precedence (`event`, `mercy`, `perk_picker`, `life_over`, `way_glimpse`, `tribulation_reward`), non-snoozable blocking alerts vs snoozable warnings, `+N !`/`+N` overflow accounting, and `low-lifespan` warning threshold.
  - Verify `TurnControls` / `focusVerbToTurnVerb` / `buildAdvanceSeasonCommand` (`0` tests!): default cultivate focus, full HUD inhibitor chain (`resolving > pending_event > open_window`), travel destination refusal & arrival/failure fallback-to-cultivate, and non-English-safe structured quiet-season detection.
  - Verify `OutlinerPanel` & `toggleFrontendPin`: pin cap `UI_OUTLINER_PINS_MAX = 12`, dedup, dead/here/travel-time states, collapse toggle, empty-state copy, and `ADR-0007` `FrontendBlock` save/load round-trip.
  - Verify `ToastStack` cap/ordering/staggered deferred trickle/warning styling, `OnboardingHintBanner` (`readDismissedHint`/`saveDismissedHint`, `tong_mon` default origin), and `FocusComparison` active brass highlight, risk bands, Foreseen vs Ambush `0%` invariant, and confirm/cancel/Esc flow.
- **Gap closed**: Cross-probe confirmed `formatLifespanLeft=0`, `formatStoneCount=0`, `formatDateLong=0`, `TurnControls=0`, `OnboardingHintBanner=0`, and `0` unit tests on `FocusComparison` or `ToastStack` trickle/cap rules.

### `U04` — `v2/apps/web/tests/v1_migrated_ui_l10n_format_and_glyphs.test.ts` (`node --test`, est. `~500` LOC `<= 600`)
- **Focus**: Locale Formatting, Spirit Stone Decomposition, PO Gloss/Hygiene & Zero-Banned-Emoji Gate (P1 (L10n & Hygiene))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (5 files, 30 v1 tests / 2,055 v1 LOC)**:
  - `unit/l10n/locale_format_test.gd` (5T, 279L)
  - `unit/ui/spirit_stone_format_test.gd` (4T, 167L)
  - `unit/l10n/font_stack_and_symbols_test.gd` (6T, 387L)
  - `integration/l10n/live_locale_switch_test.gd` (8T, 718L)
  - `unit/ui/zh_cn_locale_switch_test.gd` (7T, 504L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/components/panel_styles.ts`
  - `v2/apps/web/src/ui/widgets/historical_chart_helpers.ts`
  - `v2/apps/web/src/l10n/l10n.ts`
  - `v2/apps/web/src/l10n/po_parser.ts`
  - `v2/apps/web/src/l10n/ui_text.ts`
  - `v2/apps/web/src/ui/settings/settings_helpers.ts`
  - `assets/l10n/ui/en.po`
  - `assets/l10n/ui/vi.po`
  - `assets/l10n/ui/zh_CN.po`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `panel_styles.ts` (`formatLt`, `formatNum`, `formatRealm`, `formatSeason`, `humanizeSlug`, `rarityLabel` — all `0` tests!) and `fmtChartCompact` across all `AC-MK-10a` magnitude vectors (0, negatives, exact 10k/1M/1B, Vietnamese `N`/`Tr`/`Tỷ`, Chinese `万`/`亿`, `en_PSEUDO`).
  - Verify shipped `assets/l10n/ui/vi.po` purity: zero parenthetical English gloss leaks in VI strings, zero `[MISSING:` markers, 100% `{token}` placeholder parity with `en.po`, and `zh_CN.po` `msgctxt` + plural + `detectOsLocale` (`zh-* -> zh_CN`, `vi-* -> vi`, default `en`) round-trip.
  - Verify OFL font files and license documents exist within size budgets (`assets/fonts/**`) and cover Vietnamese diacritic + CJK subsets.
  - Static hygiene gate across all `v2/apps/web/src/ui/**/*.{ts,tsx}`: zero banned OS emojis/pictograms (`⚔`, `🛡`, `🔥`, `💀`, `⭐`, `💰`, etc.) in player-facing UI chrome (matching v1 `font_stack_and_symbols_test.gd` & `ui_domain_windows_parity_test.gd`).
  - Verify EN vs VI localization symmetry (zero raw English/snake_case leaks) across `ItemCard`, Talisman, Codex, Character, Province, Refining, Fight, and Succession helper strings.
- **Gap closed**: Cross-probe showed `panel_styles=0`, `formatLt=0`, and v2 has NO static zero-banned-emoji scanner over `v2/apps/web/src/ui/**` and NO VI parenthetical-English-gloss or OFL font-budget gate.

### `U05` — `v2/apps/web/tests/v1_migrated_ui_assets_portraits_icons.test.ts` (`node --test`, est. `~560` LOC `<= 600`)
- **Focus**: Assets, Fixed-Cast & Generic Portraits, 21 Authored Beasts, 25 Materials, Item/Status/GP Icons & 301-Way Medallions (P1 (Asset Integrity))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (7 files, 52 v1 tests / 2,488 v1 LOC)**:
  - `integration/ui/ui_beast_portraits_and_material_icons_test.gd` (4T, 347L)
  - `integration/ui/ui_great_projects_map_test.gd` (4T, 660L)
  - `unit/ui/combat_status_icons_test.gd` (9T, 460L)
  - `unit/ui/ui_item_icons_test.gd` (10T, 118L)
  - `unit/ui/ui_portraits_test.gd` (6T, 210L)
  - `unit/ui/ui_symbols_test.gd` (10T, 331L)
  - `unit/ui/ui_way_icons_and_primitives_test.gd` (9T, 362L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/components/asset_resolvers.ts`
  - `v2/apps/web/src/ui/windows/character/portrait_resolver.ts`
  - `v2/apps/web/src/render/dao_do/medallion_tables.ts`
  - `v2/apps/web/src/ui/windows/fight/art_icon_set.ts`
  - `v2/apps/web/src/ui/windows/fight/fight_dashboard_data.ts`
  - `assets/portraits/portraits.json`
  - `assets/data/creatures_linh_thu.json`
  - `assets/data/dao.json`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `resolveCharacterPortraitUrl` (`0` existing v2 tests!) against real `assets/portraits/portraits.json`: every cast entry & type bucket exists on disk, deterministic hashing gives the same person the same face while spreading peers, age/realm/sect/sex/`__p1`/`__p2` aging rules work, and unmapped named characters resolve cleanly without 404s.
  - Verify all `21` authored Spirit Beast cast portraits (`creatures_linh_thu.json` -> `assets/portraits/cast/<key>.webp`) and all `25` crafting/companion material icons resolve via `resolveBeastIcon` / `resolveItemIcon` and exist on disk (extending `wave7_fight_vfx.test.ts`'s 16 generic beast check).
  - Verify all `10` Great Project woodblock emblems (`resolveGreatProjectArt` -> `gp_<kind>.png`), all `16` element buff/debuff icons + `13` combat status icons + colorblind element variants (`resolveElementIcon`), all tie icons (`resolveTieIcon`), and distinct Succession window icon exist on disk.
  - Verify `resolveItemIcon` & `ART_ICON_SET`: every artifact base, herb, pill, plain manual cover, authored technique (hyphen/case normalized), and named item resolves without borrowing a wrong generic base icon; `REALM_FRAME_APERTURES` (`0..4`) stay strictly in `(0, 1)` bounds.
  - Verify all `301` Dao Ways in `assets/data/dao.json` resolve valid painted medallion atlas keys via `medallion_tables.ts` with zero nulls/broken fallbacks.
- **Gap closed**: Cross-probe showed `resolveCharacterPortraitUrl=0`, `REALM_FRAME_APERTURES=0`, `resolveElementIcon=0`, `resolveTieIcon=0`, `resolveGreatProjectArt=0`, and `resolvePlaceArt=0`. Broken icon paths silently produce HTTP 404s or missing art in production.

### `U06` — `v2/apps/web/tests/v1_migrated_ui_god_mode_and_arcs.test.ts` (`node --test`, est. `~560` LOC `<= 600`)
- **Focus**: God Mode v2, 10 Story Seeds, 4 Storyteller Presets, Emergent Arcs & Observer World Pulse/Lenses (P0 (Grand-Sim v2))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (4 files, 28 v1 tests / 3,626 v1 LOC)**:
  - `unit/ui/god_mode_v2_ui_contract_test.gd` (10T, 981L)
  - `unit/ui/emergent_arcs_ui_contract_test.gd` (4T, 724L)
  - `unit/ui/observer_world_pulse_and_lenses_test.gd` (6T, 1080L)
  - `unit/ui/map_lenses_v2_test.gd` (8T, 841L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/overlays/god_mode_catalog.ts`
  - `v2/apps/web/src/ui/overlays/storyteller_presets.ts`
  - `v2/apps/web/src/ui/overlays/GodModeDrawer.tsx`
  - `v2/apps/web/src/ui/overlays/hud_overlays_helpers.ts`
  - `v2/apps/web/src/ui/windows/world_legends/world_legends_helpers.ts`
  - `v2/apps/web/src/ui/windows/world_legends/WorldLegendsTabs.tsx`
  - `v2/apps/web/src/render/map/map_palettes.ts`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `STORYTELLER_PRESETS` (`0` existing v2 tests!): all `4` presets (`chronicle`, `standard`, `turbulent`, `cataclysmic`) expose clamped dials, EN/VI/ZH labels, and valid `normalizeStorytellerPresetId` fallbacks.
  - Verify `GOD_TABS`, `STORY_SEED_LOCALIZED`, `GOD_TIE_KINDS`, `GOD_WORLD_CYCLE_IDS`, `GOD_SECT_POLITICS_ACTIONS`, and `GodModeDrawer`: all 10 Story Seeds have localized EN/VI/ZH text + existing icon/banner paths, Shatter Sect requires cinnabar confirm guard, Rollback Decree requires armed confirmation with years-lost, and zero raw Unicode chrome.
  - Verify `Emergent Arcs` UI contract (`emergent=0`, `live_dramas=0` in v2 tests!): `WorldLegends` Live Dramas climax badge, cause-event deep link, Mortal fog-of-war empty/veiled redaction of co-lead & hidden events, and `ADR-0017` zero God-Mode mutation leakage from read-only Observer views.
  - Verify `ObserverWorldPulse` & `hud_overlays_helpers.ts`: `classifyHeadline` real arc/sect-war/economy/divine/cast classification across EN/VI/ZH, `buildWatchlistGroups` & `buildSpotlightEntries` cap-4/dedup/fallen detection, and `0`/`1` count badge suppression.
  - Verify `map_palettes.ts` Grand-Sim v2 lenses (`sect_realms`, `live_dramas`, `titans_relics`, `qi_density`, etc.): all 10 lenses localized EN/VI/PSEUDO, pinned 4-lens rule, `sect_realms` unique colors for neighboring Great Powers & all 9 named realms (normal & CB), and `titans_relics` colorblind hue separation `dE76 >= 26` under deuteranopia & protanopia.
- **Gap closed**: Cross-probe confirmed `STORYTELLER_PRESETS=0`, `emergent=0`, `live_dramas=0`, `titans_relics=0`, and `world_legends_helpers=0`; God Mode presets/rollback guards and Emergent Arcs fog-of-war redaction have zero behavioral tests in v2.

### `U07` — `v2/apps/web/tests/v1_migrated_ui_observer_shortcuts_and_agency.test.ts` (`node --test`, est. `~540` LOC `<= 600`)
- **Focus**: Observer Shortcuts, NPC Agency Traveler Filters, Pause Banner & Cycle 15 Observer Polish (P0 (Observer UX))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (3 files, 33 v1 tests / 4,041 v1 LOC)**:
  - `unit/ui/observer_shortcuts_and_layout_test.gd` (22T, 2533L)
  - `unit/ui/npc_agency_ui_contract_test.gd` (5T, 1126L)
  - `unit/ui/test_cycle15_ui_polish.gd` (6T, 382L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/hud/world_session_types.ts`
  - `v2/apps/web/src/ui/shell/shell_host_helpers.ts`
  - `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts`
  - `v2/apps/web/src/ui/hud/ObserverHudSuite.tsx`
  - `v2/apps/web/src/ui/hud/SeasonPauseBanner.tsx`
  - `v2/apps/web/src/ui/overlays/ObserverJournalOverlay.tsx`
  - `v2/apps/web/src/ui/overlays/hud_overlays_helpers.ts`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `world_session_types.ts` (`0` existing v2 tests!): `usesObserverTravelerSlot`, `selectActiveTravelerScope`, `withUpdatedTravelerScope`, and `TRAVELER_ORDER` (`off -> watched -> arc_leads -> elites -> off`) isolate Mortal vs Observer `FrontendBlock.map_traveler_filter` slots strictly.
  - Verify Observer keyboard & modifier arbitration (`use_shell_hotkeys.ts`, `shell_host_helpers.ts`): `Ctrl+L` never hijacked by bare `L` (World Legends), `Ctrl+F` never hijacked by bare `F` (Refining), bare `O` watchlist / `Space` pause / `.` step / `Home` follow-cam, and canonical Observer Escape priority ladder (including step-7 cluster picker / pause banner / watchlist unwind).
  - Verify detached Observer Mode chrome rules: Mortal-only buttons hidden while read-only Observer tools remain visible, `SeasonPauseBanner` (`0` tests!) 2-tab recap/resume/step/dismiss/overflow behavior, `ObserverJournalOverlay` (`0` tests!) presets/watchlist/pinned replay/toggle controls, and `Run Until` cancel/safety-cap behavior.
  - Verify NPC Agency UI contracts: Province incoming travelers visible in Observer Mode (collapsed when empty) and hidden in Mortal Mode; Character ambition/route inset visible with prominence pills in Observer Mode and veiled in Mortal Mode.
  - Verify Cycle 15 polish invariants: `WorldLegends` live locale switch `en -> vi -> en` (`bare_en_in_vi = 0`), `CharacterWindow` unrated displays `'Unrated'` instead of `'0'`, Spotlight 3-digit VI age & distinct adjacent portraits.
- **Gap closed**: Cross-probe confirmed `usesObserverTravelerSlot=0`, `selectActiveTravelerScope=0`, `withUpdatedTravelerScope=0`, `SeasonPauseBanner=0`, and `ObserverJournalOverlay=0`. Observer shortcuts and per-mode traveler persistence currently have zero unit protection.

### `U08` — `v2/apps/web/tests/v1_migrated_ui_ledger_charts_and_lineage.test.ts` (`node --test`, est. `~520` LOC `<= 600`)
- **Focus**: Historical Ledger Charts, 3-Gen Lineage Tree, Biography v2 & Cycle 4 Observer Auto-Pause Polish (P1 (Charts & Lineage))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (2 files, 37 v1 tests / 2,683 v1 LOC)**:
  - `unit/ui/ledger_charts_and_biography_v2_test.gd` (9T, 813L)
  - `unit/ui/test_cycle4_ui_polish.gd` (28T, 1870L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/widgets/historical_chart_helpers.ts`
  - `v2/apps/web/src/ui/widgets/HistoricalChartCanvas.tsx`
  - `v2/apps/web/src/ui/windows/character/character_lineage.ts`
  - `v2/apps/web/src/ui/widgets/LineageTreeCanvas.tsx`
  - `v2/apps/web/src/ui/overlays/hud_overlays_helpers.ts`
  - `v2/apps/web/src/ui/windows/world_legends/WorldLegendsTabs.tsx`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `historical_chart_helpers.ts` (`0` existing v2 tests!): `transformChartVal` linear & signed-log10 scaling (handles `0`, negatives, `NaN`/`Infinity -> null`), `computeUniqueYTicks` deduplicated sub-integer & compact K/M/B/N/Tr/万/亿 ticks, `computeLinearXTicks` linear-year spacing (never index-spaced), and `formatChartYear` / `chartText` across `en`/`vi`/`zh_CN`/`en_PSEUDO`.
  - Verify high-realms dual-axis chart scaling & vital-flows population bands remain readable without squashing high-realm lines flat and without overlapping era bands.
  - Verify `buildLineageGraph` (`0` existing v2 tests!): subject parity (`isSubject: true`), blood vs `su_mon` (`su_do`/`master`/`disciple`/`grandmaster`) branch & generation classification, deduplication of duplicate target ties, directed parent-to-child edges, and real portrait URL resolution honoring stored `sex` without silhouette fallback.
  - Verify Cycle 4 Observer polish: `story` auto-pause preset (`normalizePausePreset`) filters routine duels/bonds while preserving high-stakes realm-upset victories & climaxes, `ObserverSpotlightStrip` EN realm formatting never leaks raw Vietnamese strings, and `GodModeDrawer` rollback dropdown syncs with latest checkpoint & cooldown copy.
- **Gap closed**: Cross-probe confirmed `historical_chart_helpers=0`, `HistoricalChartCanvas=0`, `buildLineageGraph=0`, and `LineageTreeCanvas=0` — the entire chart & 3-generation lineage subsystem has zero unit test coverage in v2.

### `U09` — `v2/apps/web/tests/v1_migrated_ui_character_and_buildcraft.test.ts` (`node --test`, est. `~550` LOC `<= 600`)
- **Focus**: Character Window, 36-Verb Interact Tab, Build Preflight Strip, Buildcraft Views & Perk Picker (P0 (Core Character UI))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (6 files, 73 v1 tests / 3,827 v1 LOC)**:
  - `unit/ui/ui_character_window_test.gd` (42T, 1071L)
  - `unit/ui/ui_interact_tab_test.gd` (4T, 253L)
  - `unit/ui/ui_build_preflight_test.gd` (6T, 430L)
  - `unit/ui/ui_buildcraft_breakthrough_and_beasts_test.gd` (7T, 783L)
  - `unit/ui/ui_buildcraft_views_test.gd` (9T, 810L)
  - `unit/ui/ui_perk_picker_and_fate_test.gd` (5T, 480L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/windows/character/character_helpers.ts`
  - `v2/apps/web/src/ui/windows/character/character_logic.ts`
  - `v2/apps/web/src/ui/windows/character/CharacterOverviewTab.tsx`
  - `v2/apps/web/src/ui/windows/character/CharacterInteractTab.tsx`
  - `v2/apps/web/src/ui/windows/character/CharacterCongPhapEditor.tsx`
  - `v2/apps/web/src/ui/components/BuildPreflightStrip.tsx`
  - `v2/apps/web/src/ui/overlays/PerkPickerOverlay.tsx`
  - `assets/data/npc_interactions.json`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `character_helpers.ts` (`0` existing v2 tests!) & `character_logic.ts`: canonical tab/section ordering, `computeLevelCostFromSpec`, `computeBacklashPreviewPct`, player sheet omits Interact tab while NPC sheet defaults to Interact + look-only disables slot/breakthrough mutations, breakthrough arms-then-confirms with `burn_life` & `dan_doc` immunity, and no bottleneck block before Great Perfection.
  - Verify `CharacterInteractTab` / `character_interact_catalog.ts` (post-Wave 15 `RC15-8B-P2-01`) exposes all `36` verbs from `assets/data/npc_interactions.json` grouped by category with zero `'Coming later'` placeholders, confirm prompts on hostile/bond verbs, focus tax surfacing, and `trade -> barter` deep-link.
  - Verify `BuildPreflightStrip` (`0` existing v2 tests!) E7-E10 badges in EN & VI: keystone overrides, variant-root padlock, zero-offense warning, phantom companions, dead healing, and coexisting-stance/clock conflicts.
  - Verify Wave C2/W3-B buildcraft contracts: `not_run` out-of-fight badge vs live effect, `open_tab('fight')` normalization to `'combat'`, talisman/free-slot filtering on Character Formation tab, partial-fill diagram zero false warnings, and soft-knee breakdown in `PerkPickerOverlay`.
  - Verify `PerkPickerOverlay` & Fate tab: Pillar 2 visibility across realms/NPC/edge-off, Fated (`3` cards) vs Self-made (`8` cards) picker modes, reload-safe resume, and itemized `kind:perk` breakthrough breakdown steps.
- **Gap closed**: Cross-probe showed `character_helpers=0`, `CharacterOverviewTab=0`, `BuildPreflightStrip=0`, and v2 only tests Cong Phap slot filtering (`wave13_8b_character_manuals`) — leaving 42 v1 Character Sheet tests, all 36 interact verbs, and BuildPreflight untested.

### `U10` — `v2/apps/web/tests/v1_migrated_ui_inventory_and_item_cards.test.ts` (`node --test`, est. `~500` LOC `<= 600`)
- **Focus**: Inventory Window Ordering/Filtering & PoE2-Style ItemCardView + Provenance Lore Escaping (P1 (Items & Cards))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (3 files, 42 v1 tests / 1,693 v1 LOC)**:
  - `unit/ui/ui_inventory_window_test.gd` (27T, 595L)
  - `unit/ui/ui_item_card_test.gd` (8T, 484L)
  - `unit/ui/item_lore_tooltip_test.gd` (7T, 614L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/windows/inventory/inventory_helpers.ts`
  - `v2/apps/web/src/ui/windows/inventory/inventory_logic.ts`
  - `v2/apps/web/src/ui/components/ItemCardView.tsx`
  - `v2/apps/web/src/l10n/markup.ts`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `inventory_helpers.ts` (`filterInventoryItems=0` tests!): `INVENTORY_CATEGORIES` fixed order, equipped-first sorting + rarity labels, Vietnamese diacritic-folded search (`fold`), kind filter chips, `PAPERDOLL_SLOTS`, free vs occupied slot replacement confirm, pill arm-confirm, known manual greyed-out, look-only disables all verbs, and 200-item filter perf.
  - Verify `inventory_logic.ts`: `classifyUseTargetKind`, `canDiscardBoundArtifact`, `canPawnInventoryItem`, `findEquippedArtifactComparison` (artifact-only), `computeInventoryExtraOffsets` past 200 items, and `linh_can_qua` / `dao_slip` / `dao_an` targeting rules.
  - Verify `ItemCardView` (`0` existing v2 tests!): rolled Grade 0 (no-affix note) vs Grade 3 modifiers/ranges & compare deltas, named artifact scoped mods/unique effects/reserve arts, set artifact checklist active & inactive bonuses, and `not_run` vs live effect badge distinction.
  - Verify Provenance Lore tooltip wiring: named artifacts/techniques/diagrams resolve VI & EN provenance lore cleanly while procedural items omit lore silently, and literal `[...]` brackets in lore text are safely escaped so `parseMarkup` never misparses them as markup tags.
- **Gap closed**: Cross-probe confirmed `ItemCardView=0` and `filterInventoryItems=0`. ItemCard rendering/escaping and Inventory category/search/equip/look-only contracts have zero dedicated unit tests in v2.

### `U11` — `v2/apps/web/tests/v1_migrated_ui_abode_refining_talismans.test.ts` (`node --test`, est. `~550` LOC `<= 600`)
- **Focus**: Abode Screen, Refining 4-Tab Workbench & Talismans Screen/Touchpoints UI Contracts (P1 (Craft & Workshops))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (5 files, 44 v1 tests / 3,014 v1 LOC)**:
  - `unit/ui/ui_abode_screen_test.gd` (15T, 533L)
  - `unit/ui/ui_craft_abode_and_refining_test.gd` (7T, 816L)
  - `unit/ui/ui_refining_window_test.gd` (8T, 780L)
  - `unit/ui/ui_talisman_screen_test.gd` (5T, 285L)
  - `unit/ui/ui_talisman_touchpoints_test.gd` (9T, 600L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/windows/abode/abode_helpers.ts`
  - `v2/apps/web/src/ui/windows/abode/abode_logic.ts`
  - `v2/apps/web/src/ui/windows/refining/refining_helpers.ts`
  - `v2/apps/web/src/ui/windows/refining/refining_logic.ts`
  - `v2/apps/web/src/ui/windows/talismans/talisman_helpers.ts`
  - `v2/apps/web/src/ui/windows/talismans/talisman_logic.ts`
  - `v2/apps/web/src/ui/windows/abode/AbodeHeaderActions.tsx`
  - `v2/apps/web/src/ui/windows/abode/AbodePlotsSection.tsx`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `abode_logic.ts` & `abode_helpers.ts` (`abode_helpers=0` tests!): work dormant/active states & clamp lines, arm-confirm build/raise, next-grade realm gate, wake dormant swaps active, share-work element picker, away-from-home read-only, rent warning, `Plant All` affordability & `Harvest + Replant`, dual-furnace batch brew quote, and `abode_sleep`/`scavenge_ruin` actions.
  - Verify `refining_logic.ts` & `refining_helpers.ts`: 4-tab workbench (`REFINING_TABS`), 5 artifact role filters, unbound default, structural vs catalyst split, W4 commission & Mode-A/B masterwork reattune guards, Cap #3 paused natal bond retention, 7-tier lock precedence, localized affix-bias names (zero raw snake_case), and build-delta ribbon suppression when empty.
  - Verify `talisman_logic.ts` & `talisman_helpers.ts`: active template/tier clicks stay latched without wiping manual picks, zero raw formula tokens in descriptions/payload summaries, EN->VI zero hardcoded English, `seal_phu_bao` explicit preflight seasons, combat pouch/inspector/presets, Blind encounter Fight Prep skip, 8 non-fire reasons, and `pha_canh` breakthrough default-ON / look-only lock.
- **Gap closed**: Existing v2 `8B` tests check narrow bug regressions (rent toggle, tier clamping, guard enum) while leaving Abode work-state/Plant-All/away-readonly, Refining 4-tab/7-tier lock/affix-bias l10n, and Talisman latch/8-reasons/touchpoints unverified.

### `U12` — `v2/apps/web/tests/v1_migrated_ui_beasts_and_tribulation.test.ts` (`node --test`, est. `~500` LOC `<= 600`)
- **Focus**: Beasts Window, Companion Material Picker & Tribulation Screen UI Contracts (P1 (Companions & Endgame))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (3 files, 30 v1 tests / 1,701 v1 LOC)**:
  - `integration/beasts/beasts_window_ui_test.gd` (13T, 661L)
  - `unit/ui/companion_material_picker_test.gd` (2T, 124L)
  - `unit/tribulation/tribulation_ui_test.gd` (15T, 916L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/windows/beasts/beasts_logic.ts`
  - `v2/apps/web/src/ui/windows/beasts/BeastsTab.tsx`
  - `v2/apps/web/src/ui/windows/beasts/InsectsTab.tsx`
  - `v2/apps/web/src/ui/overlays/CompanionMaterialPicker.tsx`
  - `v2/apps/web/src/ui/windows/tribulation/tribulation_logic.ts`
  - `v2/apps/web/src/ui/windows/tribulation/tribulation_helpers.ts`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `BeastsTab` & `InsectsTab` (`beasts_logic.ts`): Spirit Beast controls & confirmations (bind/unbind/release/rename/feed/advance), Insect Colony overload banner & mode toggles (`COLONY_MODES`), busy refusal, empty state, read-only enforcement, and cross-window companion touchpoints.
  - Verify `CompanionMaterialPicker`: ineligible materials cannot be selected, catalyst value accumulation reaches target threshold cleanly, search/filter/locale refresh preserves selections, and Escape dismisses cleanly.
  - Verify `tribulation_helpers.ts` & `tribulation_logic.ts` (`tribulation_helpers=0` tests!): confirm screen displays odds/warning/boss pool with ZERO leaked secret boss draw (`AC-TK-80`), escape-art warning shows ONLY when an escape art is slotted (`AC-TK-81`), wave headers/step-mode progression/watch-fight (`AC-TK-82`), survival buff & reward choice (`AC-TK-83`), failure summary names fatal wave/boss/layer, all `TRIBULATION_BOSS_SLUGS` resolve two-phase portraits without generic human face leaks, and VI confirm/result/tooltips contain zero English leaks.
- **Gap closed**: v2 `wave13_8b_tribulation_prep` only checks `pha_canh_count` and reducedMotion; `AC-TK-80..83` UI contracts (no-leaked-draw, slotted escape-art warning, fatal-wave summary, VI zero-English leak) and `CompanionMaterialPicker` threshold rules have 0 tests in v2.

### `U13` — `v2/apps/web/tests/v1_migrated_ui_dao_do_and_ways.test.ts` (`node --test`, est. `~540` LOC `<= 600`)
- **Focus**: Đạo Đồ Planning, Search/Filters, Cluster Mastery Popover, Side Trees & 301-Way Graph Contracts (P1 (Build Tree UI))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (4 files, 44 v1 tests / 2,604 v1 LOC)**:
  - `unit/ui/ui_dao_do_test.gd` (30T, 1217L)
  - `unit/ui/ui_dao_do_mastery_test.gd` (7T, 826L)
  - `unit/ui/side_tree_view_test.gd` (3T, 219L)
  - `integration/ui/ui_the_way_test.gd` (4T, 342L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/windows/dao_do/dao_filters.ts`
  - `v2/apps/web/src/ui/windows/dao_do/dao_logic.ts`
  - `v2/apps/web/src/ui/windows/dao_do/dao_screen_helpers.ts`
  - `v2/apps/web/src/ui/windows/dao_do/MasteryPopover.tsx`
  - `v2/apps/web/src/ui/windows/dao_do/SideTreePanel.tsx`
  - `v2/apps/web/src/ui/windows/dao_do/WayPanel.tsx`
  - `v2/apps/web/src/ui/windows/dao_do/WayGlimpseModal.tsx`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `dao_filters.ts` (`computeFilteredMatches`, `formatDaoStatKey`, `buildDaoNodeTooltip`, `buildWayNodeTooltip`): kind filters, `DAO_ELEMENT_FILTERS`, diacritic-folded Vietnamese search, humanized land names, and one-stat-per-line tooltip formatting.
  - Verify Đạo Đồ planning state machine: planning shortest route adds nodes in order, clicking a planned mark prunes dependent nodes cleanly, apply refuses when plan cost > unspent points, apply arms confirm, and leaving with an uncommitted plan prompts first.
  - Verify `MasteryPopover`: 19 mastery groups, staging selection, taken-elsewhere exclusion across clusters, summary-vs-mod line deduplication, and Esc dismissal.
  - Verify `SideTreePanel`: empty state before bind, multi-tree switching, dormant `active=false` inactive reason while preserving ranks, plan add/remove/prune, and locale refresh.
  - Verify `WayPanel` & `WayGlimpseModal`: empty-state advisor heads-up, planning shortfalls & rival-node mutual exclusion, `WayGlimpseModal` slot source badges, choose/decline/Esc unwind, and `resolveWayUnlockStartId` / `resolveGlimpsedWayId`.
- **Gap closed**: v2 `wave3_dao_do.spec.ts` covers basic allocate/respec and `wave13_8b_daodo_*` covers read-only/glimpse synthesis/benchmark, leaving planning-prune, cost-refusal, Mastery taken-elsewhere exclusion, SideTree dormant/prune, and Way rival/shortfall contracts untested.

### `U14` — `v2/apps/web/tests/v1_migrated_ui_fight_log_and_autopsy.test.ts` (`node --test`, est. `~550` LOC `<= 600`)
- **Focus**: Fight Log Attribution/Folding, 2-Tab Autopsy, Auto-Pace, Foreseen War Room Secrecy & Formation Board (P1 (Combat Readability))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (4 files, 66 v1 tests / 4,131 v1 LOC)**:
  - `unit/ui/ui_fight_log_test.gd` (36T, 1524L)
  - `unit/ui/ui_fight_playback_test.gd` (15T, 773L)
  - `unit/ui/ui_fight_autopsy_and_war_room_test.gd` (7T, 839L)
  - `unit/combat/combat_feel_and_autopsy_test.gd` (8T, 995L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/audio/combat_row_state.ts`
  - `v2/apps/web/src/ui/windows/fight/fight_dashboard_data.ts`
  - `v2/apps/web/src/ui/windows/fight/fight_l10n.ts`
  - `v2/apps/web/src/ui/windows/fight/use_fight_playback.ts`
  - `v2/apps/web/src/ui/windows/fight/formation_board_helpers.ts`
  - `v2/apps/web/src/ui/windows/fight/FightLogDrawer.tsx`
  - `v2/apps/web/src/ui/windows/fight/AutopsyPanel.tsx`
  - `v2/apps/web/src/ui/windows/fight/FormationBoard.tsx`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify Fight Log rules (`FightLogDrawer=0` tests!): pulse rows excluded, same-instant art+hit ordering preserved, side & kind filtering, `reflect`/`return`/`soul`/`qi_tick` rows credited to true actor, `postMitigationDamage` accuracy, `prettySlug` kebab/snake/trigger humanization, and scrub-vs-play parity.
  - Verify `AutopsyPanel` 2-tab Verdict vs Details scorecard: side-A/B damage breakdown, fatigue & mixed non-fire reasons (`sealed_qi`, `pool_empty`), death-refusal last-act window, escape-failed truth, and missed-cast click seeking timeline.
  - Verify `computeAutoPaceMult` (`0` existing v2 tests!): cruises quiet intervals faster and eases cleanly on major casts / KO beats without churn, and respects user auto-pace toggle.
  - Verify Foreseen War Room intel secrecy: hidden/secret bosses render veiled card and leak ZERO hidden ID, name, or stats; Formation Board `slotCoord`, `buildFeedArrowPath` (`0` tests!), `polarityGlyph`, `resolveTalismanUseKind`, ward icon direct/fallback mapping, and combat belt prep.
- **Gap closed**: Cross-probe confirmed `FightLogDrawer=0`, `computeAutoPaceMult=0`, and `buildFeedArrowPath=0`. Fight log attribution, War Room boss secrecy, and Auto-Pace easing are completely untested in v2.

### `U15` — `v2/apps/web/tests/v1_migrated_ui_market_and_economy.test.ts` (`node --test`, est. `~520` LOC `<= 600`)
- **Focus**: Market Window, T1 Surplus Bulk-Sell Safety, Economy 36 Trade Goods & Trade-Good Cutout Views (P1 (Economy UI))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (4 files, 23 v1 tests / 1,673 v1 LOC)**:
  - `integration/ui/ui_market_window_test.gd` (7T, 368L)
  - `unit/ui/market_surplus_safety_test.gd` (2T, 161L)
  - `unit/ui/economy_window_test.gd` (6T, 456L)
  - `unit/ui/ui_trade_goods_views_test.gd` (8T, 688L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/windows/market/market_helpers.ts`
  - `v2/apps/web/src/ui/windows/market/market_logic.ts`
  - `v2/apps/web/src/ui/windows/economy/economy_helpers.ts`
  - `v2/apps/web/src/ui/windows/market/MarketSellTab.tsx`
  - `v2/apps/web/src/ui/windows/economy/EconomySubTabs.tsx`
  - `v2/apps/web/src/ui/components/asset_resolvers.ts`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `market_helpers.ts` & `market_logic.ts` (`computeArbitrageSummary=0` tests!): 4-tab routing, search/category/stepper/claim-box, embargo/look-only disabling, merged confirm-in-place (natal + unique + pool-shortfall), consigned rows carry `0` weight & read-only, and 200-item listing perf.
  - Verify T1 surplus safety (`market_surplus_safety_test.gd`): bulk/surplus sell helpers NEVER auto-include T1 combat pills, armed Combat Belt pills, or refining materials.
  - Verify `economy_helpers.ts` (`TRADE_GOODS_CATALOG=0` tests!): all `36` authored trade goods map to valid classes (`GOOD_TO_MARKET_CLASS`), realized net margin & crafts filter, Vietnamese diacritic search, empty-market focus guard, and Province-jump deep-links.
  - Verify trade-good cutout icon routing & class fallbacks: raw trade goods resolve transparent cutout icons cleanly without affecting non-good artifacts/pills, and Province economy rows sort descending with clean LT formatting.
- **Gap closed**: Cross-probe showed `economy_helpers=0`, `TRADE_GOODS_CATALOG=0`, and `computeArbitrageSummary=0`; T1 surplus safety (protecting Combat Belt pills & refining mats) and all-36-goods Economy/Trade-Good icon routing have zero v2 unit tests.

### `U16` — `v2/apps/web/tests/v1_migrated_ui_barter_and_auction.test.ts` (`node --test`, est. `~500` LOC `<= 600`)
- **Focus**: Barter Tier-1/Tier-2 Workflows & Auction House Live Stage / Skip-to-Starred State Machine (P1 (Trade & Auction))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (3 files, 19 v1 tests / 1,366 v1 LOC)**:
  - `integration/ui/ui_barter_and_auction_house_test.gd` (7T, 526L)
  - `unit/ui/ui_auction_house_test.gd` (7T, 204L)
  - `unit/ui/ui_economy_auctions_and_barter_test.gd` (5T, 636L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/windows/barter/barter_helpers.ts`
  - `v2/apps/web/src/ui/windows/auction/auction_helpers.ts`
  - `v2/apps/web/src/ui/windows/auction/auction_logic.ts`
  - `v2/apps/web/src/ui/windows/auction/AuctionLiveStage.tsx`
  - `v2/apps/web/src/ui/windows/market/MarketShadowDeskTab.tsx`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `barter_helpers.ts`: `WARM_MIN_ATTITUDE` Tier-1 vs Tier-2 tab selection, `selectBarterAutoBalanceIds`, `buildBarterCommitCommand`, `mergeBarterPeerMeta`, raw-ore & cargo refusal, zero-cash NPC boot notice, canonical `wtp_mult` appraisal display, and missing named-item art resolving placeholder (never generic sword).
  - Verify `auction_logic.ts` & `auction_helpers.ts` (`auction_helpers=0` tests!): `ESCROW_FEE_RATE = 0.02`, live bidding, `+15%`/`+30%` jump bids, proxy max bid, all-in, rival spite-bid/returning-lot indicators, spectator mode, and settled summary.
  - Verify Auction Skip-to-Starred cancellation state machine (`ui_auction_house_test.gd`): emits strictly one pass per unstarred lot, halts cleanly on starred lot, cancels queued deferred pass on Stop / Ask-Leave / Unstar-Upcoming / Star-Current / View-Replace / Step-Refusal, and double-start stays idempotent.
  - Verify Market Shadow Desk embargo bypass + disruption/shortage badges and Economy net-margin/wonder feasibility display (`ui_economy_auctions_and_barter_test.gd`).
- **Gap closed**: v2 `wave13/14_8c` tests boot clamping and stale draft clearing, leaving Barter auto-balance/Tier-1 haggle/zero-cash notice, `auction_helpers`, and the 7-case Auction Skip-to-Starred cancellation state machine untested.

### `U17` — `v2/apps/web/tests/v1_migrated_ui_sect_quests_social_parity.test.ts` (`node --test`, est. `~550` LOC `<= 600`)
- **Focus**: Domain Windows Parity: Sect, Quests, News, Relationships & Event/Mercy Contracts (P0 (Domain Parity))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (5 files, 55 v1 tests / 3,252 v1 LOC)**:
  - `unit/ui/ui_domain_windows_parity_test.gd` (16T, 1672L)
  - `unit/ui/ui_sect_window_test.gd` (15T, 396L)
  - `unit/ui/ui_world_sect_and_social_test.gd` (10T, 756L)
  - `unit/ui/ui_quests_news_event_test.gd` (5T, 296L)
  - `unit/ui/ui_relationships_window_test.gd` (9T, 132L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/windows/sect/sect_helpers.ts`
  - `v2/apps/web/src/ui/windows/relationships/tie_logic.ts`
  - `v2/apps/web/src/ui/windows/news/news_helpers.ts`
  - `v2/apps/web/src/ui/overlays/event_modal_helpers.ts`
  - `v2/apps/web/src/ui/windows/quests/route.tsx`
  - `v2/apps/web/src/ui/windows/sect/route.tsx`
  - `v2/apps/web/src/ui/windows/relationships/route.tsx`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `sect_helpers.ts` & Sect domain parity: member rank ladder & met/unmet gate checklist, Promote greyed-until-met + arm-confirm, Desertion standing/hostility preview, loose outsider join reasons & Great Sect travel cards, Pavilion/Treasury/Levers/Rule-28 head succession rival preview, Sovereign steering/pin/copay, dial boundaries & Thiên Xu outmatched warning.
  - Verify Quests (`Quests=0` tests in cross-probe!): journal/board/stories/actions tabs, travel-aware slack & unreachable ETA warnings, zero-season deliver presence, regional rumor leads, and Outliner quest/story/mercy routing.
  - Verify News & Event/Mercy (`event_modal_helpers.ts`, `news_helpers.ts`): uncovered chronicles hide secret facts, strategic action CTAs, `isPendingModalPayload`, `inferEventBannerId`, `resolveWireChoiceId`, `mercyOptionLabel`/`mercyOptionHint` (zero raw internal verb slugs), and `parseHintChips`.
  - Verify `tie_logic.ts` & Relationships parity: canonical group order, soft-slot cap & eviction line, two-way enmity bands, feud non-fade pill, sworn-sibling favour block, strength sorting, adopt-as-child & adoptable candidates strip with zero prior ties, and Giang Hồ social badges.
- **Gap closed**: Cross-probe confirmed `Quests=0` and only narrow Sect/Relationships helper checks in v2; `ui_domain_windows_parity_test.gd` (16T, 1,672L) and the full Sect/Quests/News/Relationships behavioral suites are not covered.

### `U18` — `v2/apps/web/tests/v1_migrated_ui_codex_rankings_wiki_finder.test.ts` (`node --test`, est. `~550` LOC `<= 600`)
- **Focus**: Codex 10 Books, Achievements Tab/Eligibility, Succession Escrow, Rankings, Wiki & Character Finder (P1 (Meta & Directory UI))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (5 files, 57 v1 tests / 2,696 v1 LOC)**:
  - `unit/codex/codex_ui_test.gd` (10T, 506L)
  - `unit/ui/ui_achievements_test.gd` (5T, 424L)
  - `unit/ui/ui_rankings_window_test.gd` (21T, 792L)
  - `unit/ui/ui_wiki_test.gd` (9T, 147L)
  - `unit/ui/character_finder_window_test.gd` (12T, 827L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/windows/codex/codex_helpers.ts`
  - `v2/apps/web/src/ui/windows/succession/succession_helpers.ts`
  - `v2/apps/web/src/ui/windows/succession/succession_logic.ts`
  - `v2/apps/web/src/ui/windows/succession/use_succession_inventory.ts`
  - `v2/apps/web/src/ui/windows/wiki/wiki_helpers.ts`
  - `v2/apps/web/src/ui/windows/character_finder/finder_helpers.ts`
  - `v2/apps/web/src/ui/windows/rankings/route.tsx`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `codex_helpers.ts` (`0` tests!) & Achievements UI: all `10` Codex books + synthetic `11th` Achievements tab, seen-vs-known styling, Secrets book shows candidate rumours ONLY (never exposes rolled hidden site), Lives chronicle, Self-Made/Cheated eligibility warning banners, and persistent quarantine banner Esc unwind.
  - Verify `succession_helpers.ts` / `succession_logic.ts` / `use_succession_inventory.ts`: epitaph & karma breakdown, unaffordable heir greying, perk-extra clamping, fallen-sect lineage disabled, abode escrow & unaffordable reattune warning, and heir estate priority heirloom picker.
  - Verify Rankings behavioral contract: top rows + gap + player-around + tail-gap slicing, player row marked in words, search finds rows hidden inside collapsed gaps with true rank, Realm column on Vấn Đỉnh tab, off-state notice, provisional tint, change-delta (`up`/`down`/`held`/`new`/`—` when `rank_delta_available=false`), Sect Hegemony tab & tournament champion badges.
  - Verify `wiki_helpers.ts` (`resolveDeepLinkCategory=0` tests!): `WIKI_TABS`, `normalizeWikiSubject`, `wikiSlugLeaf`, bare ID -> term resolution, diacritic search, unknown-key fallback, and v2 trait medallions.
  - Verify `finder_helpers.ts` & Character Finder: 5k pagination (`50`/page), 4 quick preset chips, Vietnamese diacritic-insensitive search (`matchesFinderQuery`), momentum/trait/drama filters & drama accent pill, and Mortal intervene gating.
- **Gap closed**: Cross-probe confirmed `codex_helpers=0`, `resolveDeepLinkCategory=0`, and zero unit tests on Rankings gap/search/delta rules, Codex candidate-rumour masking, Achievements eligibility banners, or Finder presets/drama filters.

### `U19` — `v2/apps/web/tests/v1_migrated_ui_places_provinces_projects.test.ts` (`node --test`, est. `~540` LOC `<= 600`)
- **Focus**: Places Panel, Province Window, Great Projects Windows (7 F5 States), TextPanel & Map Context Actions (P1 (World & Places UI))
- **Runner**: `node --test` (zero Playwright dependency; use Node 22 `.js -> .ts` hook pattern matching `wave14_8*.test.ts`)
- **Source v1 suites (5 files, 65 v1 tests / 3,480 v1 LOC)**:
  - `unit/ui/ui_places_panel_test.gd` (10T, 459L)
  - `unit/ui/ui_province_panel_test.gd` (25T, 652L)
  - `integration/ui/ui_great_projects_windows_test.gd` (5T, 693L)
  - `unit/ui/ui_text_panel_test.gd` (17T, 949L)
  - `unit/ui/ui_map_context_menu_test.gd` (8T, 727L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/ui/overlays/map_context_actions.ts`
  - `v2/apps/web/src/ui/components/asset_resolvers.ts`
  - `v2/apps/web/src/ui/overlays/PlacesPanelOverlay.tsx`
  - `v2/apps/web/src/ui/components/PlaceLandPlate.tsx`
  - `v2/apps/web/src/ui/components/TextPanel.tsx`
  - `v2/apps/web/src/ui/windows/provinces/ProvinceWorksTab.tsx`
  - `v2/apps/web/src/ui/windows/provinces/ProvincePlacesTab.tsx`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify `PlacesPanelOverlay`: zero unresolved route ellipsis strings, 5 filter chips (`All`/`Seats`/`Towns`/`Markets`/`Natural`), diacritic-insensitive search across name/region/holder, current region & `Here` pinned first, sort modes, travel/teleport fee route card, locked Here actions, and Great Project text summary/jump.
  - Verify `Province` window & `PlaceLandPlate` (`0` tests!): name/holder/4 summary numbers, wilderness passing output with zero mortal population, population display (`1` settlement unit = `1,000` mortals), good classes named by kind & rarity band, known place links, and `19`-biome deterministic `resolvePlaceArt` (`0` tests!) covering all biomes & dev-tier guards.
  - Verify Great Projects windows (`ui_great_projects_windows_test.gd`): non-eligible province hides section cleanly, all `7` Formula-F5 active perk states & access toggle, and Abode monument states (locked residence, away, grade drop, Tụ Linh Trận upkeep cut).
  - Verify `TextPanel` (`Place Details`, `Market`, `People Here`): cartouche fallback, locked badge without OS emoji, empty market never duplicates no-stock notice, 23-cultivator scroll top without spill, and banner lightbox Esc dismiss.
  - Verify `map_context_actions.ts`: `parseMapContextPayload`, `inferOutlinerPinKind`, `buildUpdatedOutlinerPins`, `TELEPORT_ARRAY_PLACE_IDS`, `hasBlinkMarkCapability`, and full option-matrix / clamping / dismiss rules.
- **Gap closed**: Cross-probe confirmed `resolvePlaceArt=0`, `PlaceLandPlate=0`, and zero unit tests on `PlacesPanel` filtering/sorting, Province wilderness/1,000-mortal scaling, Great Projects 7 F5 states, or `TextPanel` empty/scroll invariants.

### `U20` — `v2/apps/web/tests/v1_migrated_ui_scale_and_responsive.spec.ts` (`playwright`, est. `~420` LOC `<= 600`)
- **Focus**: UI Scale Rule (75%..150%), CSS Cascade Inheritance & Responsive 720p/1080p/1440p Layout Containment (P0 (Scale & A11y E2E))
- **Runner**: `playwright` (`pnpm --dir v2 --filter web test:e2e`; real Chromium DOM/CSS/WASM worker)
- **Source v1 suites (1 files, 8 v1 tests / 206 v1 LOC)**:
  - `unit/ui/ui_scale_rule_test.gd` (8T, 206L)
- **Exact v2 modules / surfaces to test against**:
  - `v2/apps/web/src/theme/rosewood.css`
  - `v2/apps/web/src/ui/shell/ui_windows_config.ts`
  - `v2/apps/web/src/ui/settings/settings_helpers.ts`
  - Playwright routes/testids: `[data-theme="rosewood"]`, `[data-testid="settings-modal"]`, `[data-testid="slider-ui-scale"]`, `[data-testid="window-host-drawer"]`, `[data-testid="top-hud-bar"]`, `[data-testid="map-bottom-bar"]`
- **Exact behavioral assertions & invariants to migrate**:
  - Verify pure `ui_windows_config.ts` (`computePanelDrawerWidthPx=0` tests!) and `clampUiScale`: compact threshold `1500 px`, `panel_share = 0.33`, all `13` `UI_WIDTH_OVERRIDE_KINDS`, min-width floor `420/440 px`, and effective scale never shrinks layout below `1280×720` equivalent safe bounds.
  - In real Chromium DOM across `1280×720`, `1920×1080`, and `2560×1440`: drive `[data-testid="slider-ui-scale"]` across `75%`, `100%`, `125%`, and `150%` and assert computed `--ttd-ui-scale` and `--ttd-text-body` scale proportionally inside `<main data-theme="rosewood">`, inside `window-host-drawer`, AND inside body-portaled `settings-modal` / `tooltip-card-0` (regression guard for `RC15-8A-P1-01`).
  - Assert zero horizontal viewport overflow, zero clipped primary HUD controls (`top-hud-bar`, `map-bottom-bar`, `turn-controls`), and readable computed font sizes (`>= 11px` at `100%`) at every scale × viewport combination.
- **Gap closed**: Cross-probe confirmed `--ttd-ui-scale=0`, `applyDisplayPrefsToDocument=0`, and `computePanelDrawerWidthPx=0`. `wave5_l6_matrix.spec.ts` only tests `100%` scale — which is why `RC15-8A-P1-01` (`<main data-theme="rosewood">` resetting `--ttd-ui-scale: 1`) slipped past all Wave 1–14 tests!

### `U21` — `v2/apps/web/tests/v1_migrated_ui_multiturn_soak.spec.ts` (`playwright`, est. `~480` LOC `<= 600`)
- **Focus**: 8-Season (2-Year) Live WASM Multi-Turn UI Soak & Live Locale-Switch Sim-Hash Invariance (P0 (Live Turn Soak E2E))
- **Runner**: `playwright` (`pnpm --dir v2 --filter web test:e2e`; real Chromium DOM/CSS/WASM worker)
- **Source v1 suites (1 files, 3 v1 tests / 775 v1 LOC)**:
  - `integration/ui/ui_multiturn_soak_test.gd` (3T, 775L)
- **Exact v2 modules / surfaces to test against**:
  - Playwright live WASM shell: `[data-testid="btn-import-y200"]`, `[data-testid="btn-next-season"]`, `[data-testid="select-turn-focus"]`, `[data-testid="stat-sim-hash"]`, `[data-testid="overlay-event_modal"]`, `[data-testid="overlay-perk_picker"]`, `[data-testid="way-glimpse-modal"]`, `[data-testid="window-host-drawer"]`, `[data-testid="settings-modal"]`
- **Exact behavioral assertions & invariants to migrate**:
  - Self-test the forbidden-string scanner on synthetic fixtures (`[MISSING:`, `{token}`, `NaN`, `undefined`, banned OS emojis) confirming 100% detection with 0 false positives.
  - Drive a real seeded WASM Y200 session across **8 consecutive seasons (2 full years: Spring -> Summer -> Autumn -> Winter × 2)** at BOTH `1920×1080` full mode and `1280×720` compact mode via real UI `[data-testid="btn-next-season"]` clicks.
  - Resolve every triggered blocking modal (`event_modal`, `mercy`, `perk_picker`, `way_glimpse`, `tribulation_reward`) through real DOM clicks while auditing rendered text for zero forbidden patterns, zero raw emojis, zero orphan overlays, and zero console/page/WebGL errors.
  - Mid-soak live locale switch (`en -> vi -> zh_CN -> en` via `[data-testid="settings-modal"]`): assert `[data-testid="stat-sim-hash"]` remains bit-identical before and after switching locales (zero sim state mutation).
- **Gap closed**: Cross-probe confirmed `advanceSeason=0` and `btn-next-season=0` across ALL Playwright `.spec.ts` files in `v2/apps/web/tests/`! Not a single v2 Playwright spec advances even 1 season through the live UI, making multi-turn modal/state-sync regressions invisible to CI.

### `U22` — `v2/apps/web/tests/v1_migrated_ui_observer_e2e.spec.ts` (`playwright`, est. `~520` LOC `<= 600`)
- **Focus**: Grand-Sim v2 Observer Mode & God Mode End-to-End Browser Flow (Shortcuts, Zero-Overlap Layout, Lenses & Meddle) (P0 (Observer/God E2E))
- **Runner**: `playwright` (`pnpm --dir v2 --filter web test:e2e`; real Chromium DOM/CSS/WASM worker)
- **Source v1 suites (1 files, 3 v1 tests / 359 v1 LOC)**:
  - `unit/ui/grand_sim_v2_end_to_end_ui_test.gd` (3T, 359L)
- **Exact v2 modules / surfaces to test against**:
  - Playwright live WASM Observer & Mortal shell: `[data-testid="overlay-observer_journal"]`, `[data-testid="btn-observer-toggle"]`, `[data-testid="observer-clock-bar"]`, `[data-testid="observer-spotlight-strip"]`, `[data-testid="observer-watchlist-popover"]`, `[data-testid="observer-world-pulse-dock"]`, `[data-testid="season-pause-banner"]`, `[data-testid="overlay-god_mode"]`, `[data-testid="window-world_legends"]`, `[data-testid="window-character_finder"]`, `[data-testid="map-lens-popover"]`
- **Exact behavioral assertions & invariants to migrate**:
  - Launch real Observer Mode on Y200 world and verify bounding-rect zero-overlap invariants across `observer-clock-bar`, `observer-spotlight-strip`, `observer-world-pulse-dock`, `season-pause-banner`, `map-bottom-bar`, and `top-hud-bar` at BOTH `1280×720` and `1920×1080`.
  - Verify real keyboard shortcut arbitration in Browser DOM: in Observer Mode `Ctrl+L` opens Load/GameMenu without triggering bare `L` (World Legends); in Mortal Mode `Ctrl+F` opens Character Finder while bare `F` opens Refining; `Shift+1..0` switches lenses even while `map-lens-popover` is open (`RC15-7A-P2-02`); `Escape` unwinds popovers -> drawers -> modals in LIFO/z-order (`RC15-8A-P1-08`).
  - Cycle Grand-Sim v2 lenses (`sect_realms`, `live_dramas`, `titans_relics`), open `character_finder` & `world_legends`, and verify `[data-testid="stat-sim-hash"]` stays bit-identical across all read-only Observer actions (`ADR-0002`/`ADR-0017`).
  - Open `overlay-god_mode`, verify Sandbox opt-in gate, switch tabs (`sculpt`/`fate`/`world`/`forge`) confirming DOM input `.value` clears cleanly (`RC15-8A-P2-05`), execute a Story Seed / divine op, and verify zero console/page/WebGL errors.
- **Gap closed**: Existing v2 Playwright specs only open `overlay-god_mode` / `overlay-observer_journal` inside synthetic wave4/L6 harnesses without ever toggling live Observer Mode, checking 720p/1080p Observer HUD bounding rects, or testing live `Ctrl+L`/`Ctrl+F`/`Shift+digit` shortcut arbitration.

## 3. Complete 141-Row Classification Table (`57` `SKIP_GODOT_ONLY_OR_SUPERSEDED` + `84` `MIGRATE_UI_CONTRACT` = `141`)

Every row matches `R8_T01_v1_test_gap.md` Section 3.3 (`1..141`) in exact index order (`0` omitted, `0` duplicated).

| # | v1 Oracle Test File | Tests | LOC | Classification | Target Cluster / Exact Covering v2 File(s) | Evidence / Rationale |
|---:|---|---:|---:|---|---|---|
| 1 | `integration/beasts/beasts_window_ui_test.gd` | 13 | 661 | `MIGRATE_UI_CONTRACT` | **`U12`** -> `v2/apps/web/tests/v1_migrated_ui_beasts_and_tribulation.test.ts` (`node --test`) | Integration tests for M1 Spirit Beasts Story 009 (`m1-sb-009`): BeastsWindow responsive B3/B6 layout, ADR-0006/ADR-0005 isolation, P... |
| 2 | `integration/l10n/ime_and_accesskit_guards_test.gd` | 4 | 338 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/scripts/test-l10n-audio-units.mjs`, `v2/apps/web/tests/wave13_8a_input_esc_shell.test.ts`, `v2/apps/web/tests/wave13_8b_fight_daodo_l10n_esc.test.ts`, `v2/apps/web/tests/wave4_windows_2b.spec.ts`, planned `v2/apps/web/tests/wave15_8a_settings_hotkeys.test.ts` (`RC15-8A-P1-08`) | Godot 4.7.1 AccessKit tri-state `-1` is Godot-only; IME preedit hotkey suppression, `keyCode 229`, Unikey safety, and first-Esc blur-or-cancel before close are thoroughly covered in v2. |
| 3 | `integration/l10n/live_locale_switch_test.gd` | 8 | 718 | `MIGRATE_UI_CONTRACT` | **`U04`** -> `v2/apps/web/tests/v1_migrated_ui_l10n_format_and_glyphs.test.ts` (`node --test`) | Integration tests for Story m3-l10n-004 AC-1 & AC-2 (AC-L10N-10, AC-L10N-11, AC-L10N-12, W8): - Tier-1 .po catalog coverage (pure VI... |
| 4 | `integration/l10n/ui_l10n_ime_refresh_test.gd` | 4 | 420 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave5_l6_matrix.spec.ts`, `v2/apps/web/scripts/test-l10n-audio-units.mjs`, `v2/apps/web/tests/wave13_8a_input_esc_shell.test.ts`, `v2/apps/web/tests/wave13_8a_l10n_client.test.ts`, `v2/apps/web/tests/wave14_8a_shell_overlays.test.ts` | Godot `GameWindow.refresh_locale()` & deprecated `.gd` call scan; v2 React `useWindowLocale()` live refresh across all 24 routes & 9 overlays × 3 locales is verified in L6 matrix + <50 ms warm swap in `test-l10n-audio-units.mjs`. |
| 5 | `integration/meta/achievements_terminal_parity_test.gd` | 3 | 241 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot DebugTerminal CLI); achievement rules/evaluators in R8_T01 M18 `sim-session` | Tests Godot `TerminalApp`/`TerminalViews.achievements()` CLI output and `--set` debug flag; v2 has no Godot DebugTerminal. |
| 6 | `integration/session/session_predelete_teardown_test.gd` | 5 | 163 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot Object `NOTIFICATION_PREDELETE`) | Godot-specific `NOTIFICATION_PREDELETE` crash guard for dropping `GameSession` without explicit shutdown; Rust RAII `Drop` enforces teardown in v2. |
| 7 | `integration/session/session_query_and_llm_guards_test.gd` | 7 | 435 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/tests/sim-oracle-tests/tests/dag_purity.rs`, `v2/crates/sim-session/tests/action_vectors_oracle.rs` | Godot `FileAccess` l10n bypass guard + parked `LlmClient`/`LlmService` DI transport tests (LLM parked per standing rules); v2 enforces pure-peek via Rust crate DAG. |
| 8 | `integration/ui/guidance_ui_and_determinism_test.gd` | 8 | 452 | `MIGRATE_UI_CONTRACT` | **`U03`** -> `v2/apps/web/tests/v1_migrated_ui_hud_turn_and_guidance.test.ts` (`node --test`) | M2 Guidance Layer Story 005 integration, UI surface, and AC-GL-28 determinism parity tests. Covers: AlertRow (F1 sort, compact/wide... |
| 9 | `integration/ui/ui_all_screens_crawl_test.gd` | 1 | 780 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave5_l6_matrix.spec.ts`, `v2/apps/web/tests/wave3_windows.spec.ts`, `v2/apps/web/tests/wave4_windows_2a.spec.ts`, `v2/apps/web/tests/wave4_windows_2b.spec.ts` | Strictly exceeded by v2 L6 matrix crawling all 24 routes + 9 overlays × 1080p/720p × `en`/`vi`/`zh_CN` with layout overflow/clip/tiny-font audits, locale audits, and 30-cycle `ResourceScope` leak checks. |
| 10 | `integration/ui/ui_audio_dropin_and_settings_test.gd` | 4 | 352 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/scripts/test-l10n-audio-units.mjs`, `v2/apps/web/tests/wave7_audio.test.ts`, `v2/apps/web/tests/wave7_audio_directors.test.ts`, `v2/apps/web/tests/wave13_7b_audio.test.ts`, `v2/apps/web/tests/wave14_8a_shell_overlays.test.ts`, planned `v2/apps/web/tests/wave15_8a_settings_hotkeys.test.ts` | 5-bus Web Audio persistence, bus sync, zero session RNG, and settings audio controls are fully covered across v2 audio & settings Node suites. |
| 11 | `integration/ui/ui_barter_and_auction_house_test.gd` | 7 | 526 | `MIGRATE_UI_CONTRACT` | **`U16`** -> `v2/apps/web/tests/v1_migrated_ui_barter_and_auction.test.ts` (`node --test`) | Integration tests for Story m1-mk-010 (BarterWindow Tier-1 & Tier-2 Tabs, AuctionHouse FullScreenHost UI, CharacterWindow Trade -> B... |
| 12 | `integration/ui/ui_beast_portraits_and_material_icons_test.gd` | 4 | 347 | `MIGRATE_UI_CONTRACT` | **`U05`** -> `v2/apps/web/tests/v1_migrated_ui_assets_portraits_icons.test.ts` (`node --test`) | Integration tests for Phase D art assets: - 21 authored Spirit Beast portraits (assets/portraits/cast/<key>.webp, 1024x1536) |
| 13 | `integration/ui/ui_great_projects_map_test.gd` | 4 | 660 | `MIGRATE_UI_CONTRACT` | **`U05`** -> `v2/apps/web/tests/v1_migrated_ui_assets_portraits_icons.test.ts` (`node --test`) | Story 005 integration tests: Great Projects (#49) near/far map overlays (Elements 36–37), holder_kind-aware Chronicle / Season Summa... |
| 14 | `integration/ui/ui_great_projects_windows_test.gd` | 5 | 693 | `MIGRATE_UI_CONTRACT` | **`U19`** -> `v2/apps/web/tests/v1_migrated_ui_places_provinces_projects.test.ts` (`node --test`) | Story 006 (d1-great-projects): ProvinceWindow (P3 Works / P3 Places), AbodeScreen (A1b Monument / Phase-2 Own-Ground / Tu Linh Tran... |
| 15 | `integration/ui/ui_map_streaming_test.gd` | 3 | 75 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave7_map_parity.test.ts`, `v2/apps/web/tests/wave13_7a_progressive_cache.test.ts`, `v2/apps/web/tests/wave14_7a_map.test.ts`, planned `v2/apps/web/tests/wave15_7a_map.test.ts` (`RC15-7A-P1-02`) | Streamed `paper_hi` chunk loading, 30-chunk/96 MiB hysteresis pool, instant zoom under `reducedMotion`, and terrain shader water masking are fully covered in v2. |
| 16 | `integration/ui/ui_market_window_test.gd` | 7 | 368 | `MIGRATE_UI_CONTRACT` | **`U15`** -> `v2/apps/web/tests/v1_migrated_ui_market_and_economy.test.ts` (`node --test`) | Integration tests for Story m1-mk-009 (MarketWindow, InventoryWindow Consigned rows, ADR-0005/0006/0010/0013, AC-2, AC-3, AC-4 perfo... |
| 17 | `integration/ui/ui_multiturn_soak_test.gd` | 3 | 775 | `MIGRATE_UI_CONTRACT` | **`U21`** -> `v2/apps/web/tests/v1_migrated_ui_multiturn_soak.spec.ts` (`playwright`) | Multi-turn UI soak integration test across 8 consecutive seasons (2 full years: Xuân, Hạ, Thu, Đông × 2). |
| 18 | `integration/ui/ui_the_way_test.gd` | 4 | 342 | `MIGRATE_UI_CONTRACT` | **`U13`** -> `v2/apps/web/tests/v1_migrated_ui_dao_do_and_ways.test.ts` (`node --test`) | Integration test suite for Milestone 3 The Way Story 004 (`m3-way-004`, `ADR-0016` Decision 6, `ADR-0005`, `ADR-0006`, `ADR-0010`, `... |
| 19 | `integration/world/world_core_s2_parity_test.gd` | 11 | 985 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/crates/sim-session/tests/step_replay_oracle.rs`, `v2/crates/sim-session/tests/soak_35_checks.rs` | Godot C++17 `world_core` Kernel 5/6 GDExtension vs GDScript parity; v2 has one pure-Rust `sim-world` validated against oracle replay & 35-check soak. |
| 20 | `unit/balance/autoplay_memory_teardown_test.gd` | 3 | 213 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot `RefCounted`/`NativePack` weakref GC) | Godot GDScript `RefCounted` / `WeakRef` leak guard and GDScript autoplay loop teardown. |
| 21 | `unit/balance/balance_harness_test.gd` | 13 | 668 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/crates/sim-session/tests/soak_35_checks.rs` | Godot headless CLI `balance_harness.gd` flag parser & GDScript autoplay loop; v2 uses Rust `sim-cli` / `soak_runner`. |
| 22 | `unit/codex/codex_ui_test.gd` | 10 | 506 | `MIGRATE_UI_CONTRACT` | **`U18`** -> `v2/apps/web/tests/v1_migrated_ui_codex_rankings_wiki_finder.test.ts` (`node --test`) | Deterministic UI tests for Codex & Karmic Carryover (#12) Wave 3 B3 windows: - CodexWindow: 10 books, seen-vs-known ink styling & st... |
| 23 | `unit/combat/combat_feel_and_autopsy_test.gd` | 8 | 995 | `MIGRATE_UI_CONTRACT` | **`U14`** -> `v2/apps/web/tests/v1_migrated_ui_fight_log_and_autopsy.test.ts` (`node --test`) | Wave 1 Lane W1-B (Gameplay & Game Feel Polish R2) regression suite: 1. T1-02a: Shield Ward qi_base scaling, tal_ward until_w expiry... |
| 24 | `unit/combat/fight_sensory_vfx_sfx_test.gd` | 5 | 402 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave7_audio.test.ts`, `v2/apps/web/tests/wave7_fight_vfx.test.ts`, `v2/apps/web/tests/wave13_7b_audio.test.ts`, `v2/apps/web/tests/wave13_7b_fight_safety.test.ts`, `v2/apps/web/tests/wave14_7b_vfx_audio.test.ts`, planned `v2/apps/web/tests/wave15_7b_vfx_audio.test.ts` | Companion SFX families/species, KO climax under `reducedMotion`, all 10 painted ward silhouettes, and combat mechanic stings are covered in v2 Wave 7/13/14/15 `7B` suites. |
| 25 | `unit/combat/fight_vfx_sfx_recipe_test.gd` | 20 | 3799 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave7_fight_vfx.test.ts`, `v2/apps/web/tests/wave7_audio.test.ts`, `v2/apps/web/scripts/test-l10n-audio-units.mjs`, `v2/apps/web/tests/wave13_7b_fight_safety.test.ts`, `v2/apps/web/tests/wave13_8b_fight_flash_cap.test.ts`, `v2/apps/web/tests/wave13_8b_fight_sfx_budget.test.ts`, `v2/apps/web/tests/wave14_7b_vfx_audio.test.ts`, `v2/apps/web/tests/wave3_fight.spec.ts`, planned `v2/apps/web/tests/wave15_7b_vfx_audio.test.ts` (`RC15-7B-P0-01`..`P2-01`) | All 668 art & 57 ward recipes, 27 props, 14 xianxia rigs, 8 status auras, 10 wards, 15 `trib_*` flipbooks, photosensitive `<= 3 flash/s` cap, `reducedMotion`, and 4-layer `CombatSfxMixer` polyphony/jitter/ducking/scrub are exceeded in v2. |
| 26 | `unit/core/core_native_and_persistence_regressions_test.gd` | 8 | 589 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/apps/desktop/scripts/test-desktop-persistence.mjs`, `v2/apps/web/scripts/test-l10n-audio-units.mjs` | Godot C++17 `NativeWorldGeo`/`WorldSimCore` FFI bounds + parked `LlmClient` IPv6 parsing; non-ASCII save slot delete (`BUG-0032`) is covered by v2 desktop persistence & `45/45` `safe_slot_stem` parity. |
| 27 | `unit/core/data_registry_cache_test.gd` | 10 | 809 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot `data.bin` / `world_cache.bin` binary cache) | Godot-only Tier-0 `data.bin` / `world_cache.bin` / `.gdc` binary cache invalidation; v2 loads typed JSON directly via `sim-data`. |
| 28 | `unit/core/profile_store_hardening_test.gd` | 4 | 362 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/tests/sim-oracle-tests/tests/dag_purity.rs`, `v2/apps/desktop/scripts/test-desktop-persistence.mjs` | Godot `src/core/` static GDScript layering & Godot `AtomicFileStore` quarantine; superseded by v2 Rust DAG purity + desktop atomic-write/quarantine suite. |
| 29 | `unit/debug_terminal/debug_terminal_protocol_test.gd` | 10 | 472 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot DebugTerminal NDJSON CLI) | Godot DebugTerminal `--json` / `--stay-open` NDJSON protocol; replaced in v2 by typed `sim-api` `WireRequest` & `sim-cli`. |
| 30 | `unit/debug_terminal/terminal_hardening_test.gd` | 13 | 644 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/crates/sim-session/tests/wave14_5b_lifecycle.rs`, `v2/crates/sim-session/tests/action_vectors_oracle.rs` | Godot DebugTerminal CLI parser & command hardening; modal precedence and command validation are covered in Rust `sim-session`. |
| 31 | `unit/debug_terminal/terminal_io_stdin_test.gd` | 7 | 91 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot 4.7.1 Windows stdin pipe) | Godot 4.7.1 Windows `OS.read_string_from_stdin` pipe buffering quirk. |
| 32 | `unit/l10n/font_stack_and_symbols_test.gd` | 6 | 387 | `MIGRATE_UI_CONTRACT` | **`U04`** -> `v2/apps/web/tests/v1_migrated_ui_l10n_format_and_glyphs.test.ts` (`node --test`) | Unit tests for Story m3-l10n-003 (AC-1, AC-2, AC-3): - Bundled OFL CJK serif subset (<= 4.0 MB) and OFL geometric symbol subset (< 5... |
| 33 | `unit/l10n/loc_runtime_test.gd` | 4 | 547 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/scripts/test-l10n-audio-units.mjs`, `v2/apps/web/tests/wave13_8a_l10n_client.test.ts`, `v2/apps/web/tests/wave14_8a_shell_overlays.test.ts`, planned `v2/apps/web/tests/wave15_8a_shell_overlays.test.ts` | Godot `TranslationDomain` `.po`/`.mo` loader; v2 `po_parser.ts` + `L10nStore` already verify all 8,669 en/vi + 5,012 zh_CN entries, 19 `msgctxt`, 6 float plurals (`1.4`), single-pass substitution, `en_PSEUDO`, and `<50 ms` warm swap. |
| 34 | `unit/l10n/locale_format_test.gd` | 5 | 279 | `MIGRATE_UI_CONTRACT` | **`U04`** -> `v2/apps/web/tests/v1_migrated_ui_l10n_format_and_glyphs.test.ts` (`node --test`) | Unit tests for Story m3-l10n-002 AC-3 (AC-L10N-08, AC-L10N-09): - Profile-driven LocaleFormat across vi, en, zh_CN, and zh_TW (zero... |
| 35 | `unit/narrative/narrator_test.gd` | 4 | 278 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (parked LLM Narrator); free-exit guard absorbed in R8_T01 M15 `sim-story` | Parked v1 LLM prompt assembly & stray-number fallback tests; non-LLM `EventValidator` free-exit guard is already scheduled in R8_T01 `M15`. |
| 36 | `unit/ranking/rating_workers_test.gd` | 6 | 209 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/crates/sim-world/tests/world_sects_ties.rs` (`rating_bg_compile`) | Godot `--rating-worker` subprocess & `TTD_RATING_WORKER=1` recursion guard; v2 uses in-process Rayon parallelism. |
| 37 | `unit/session/game_query_compliance_test.gd` | 6 | 302 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/tests/sim-oracle-tests/tests/dag_purity.rs` | Godot static GDScript grep banning `TerminalViews`/`FileAccess` in `GameQuery`; structurally enforced by v2 Rust crate DAG. |
| 38 | `unit/session/world_db_cache_eviction_test.gd` | 4 | 254 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/tests/sim-oracle-tests/tests/dag_purity.rs` | Godot `WorldDB.evict_all_caches()` static GDScript DIP guard; v2 has no GDScript singleton cache layer. |
| 39 | `unit/tribulation/tribulation_ui_test.gd` | 15 | 916 | `MIGRATE_UI_CONTRACT` | **`U12`** -> `v2/apps/web/tests/v1_migrated_ui_beasts_and_tribulation.test.ts` (`node --test`) | Wave 3 Track A3 UI & Terminal tests for Heavenly Tribulation (#22): AC-TK-80..83. Verifies TribulationScreen (attempt confirmation,... |
| 40 | `unit/ui/audio_toast_and_turn_feel_test.gd` | 6 | 418 | `MIGRATE_UI_CONTRACT` | **`U03`** -> `v2/apps/web/tests/v1_migrated_ui_hud_turn_and_guidance.test.ts` (`node --test`) | Wave 1 Lane W1-F verification for 2026-12-14 Gameplay & Game Feel Polish Campaign: - AudioCueRouter: 139/139 MapWindowRouter actions... |
| 41 | `unit/ui/character_finder_window_test.gd` | 12 | 827 | `MIGRATE_UI_CONTRACT` | **`U18`** -> `v2/apps/web/tests/v1_migrated_ui_codex_rankings_wiki_finder.test.ts` (`node --test`) | Phase 4 (Lane P4-A — Story S4.1): Contract & UI unit test suite for [CharacterFinderWindow] (`src/ui/windows/character_finder_window... |
| 42 | `unit/ui/combat_status_icons_test.gd` | 9 | 460 | `MIGRATE_UI_CONTRACT` | **`U05`** -> `v2/apps/web/tests/v1_migrated_ui_assets_portraits_icons.test.ts` (`node --test`) | Combat element buff/debuff icons, restored original status icons, borderless/arrow-free FightChip with below-icon count plate, and G... |
| 43 | `unit/ui/companion_material_picker_test.gd` | 2 | 124 | `MIGRATE_UI_CONTRACT` | **`U12`** -> `v2/apps/web/tests/v1_migrated_ui_beasts_and_tribulation.test.ts` (`node --test`) | Unit tests for CompanionMaterialPicker (`src/ui/windows/companion_material_picker.gd`, AC-4). Ineligible material cannot be selected |
| 44 | `unit/ui/economy_window_test.gd` | 6 | 456 | `MIGRATE_UI_CONTRACT` | **`U15`** -> `v2/apps/web/tests/v1_migrated_ui_market_and_economy.test.ts` (`node --test`) | Unit tests for Lane 2B: EconomyWindow + WindowHost deep-linking + MapView MODE_GOODS cutout icons. Verifies ADR-0005 (zero built-in... |
| 45 | `unit/ui/emergent_arcs_ui_contract_test.gd` | 4 | 724 | `MIGRATE_UI_CONTRACT` | **`U06`** -> `v2/apps/web/tests/v1_migrated_ui_god_mode_and_arcs.test.ts` (`node --test`) | Dedicated Phase 4 Emergent Arcs UI Contract Suite (`#99 P2-2`, `#100 P1-3`, `#115`): 1. `WorldLegendsWindow` Tab 5 Live Dramas (Obse... |
| 46 | `unit/ui/god_mode_v2_ui_contract_test.gd` | 10 | 981 | `MIGRATE_UI_CONTRACT` | **`U06`** -> `v2/apps/web/tests/v1_migrated_ui_god_mode_and_arcs.test.ts` (`node --test`) | Phase 3 (Lane P3-B — Story S3.2) UI Contract Suite: - `GodModeDrawer` Tab 6 (`Rules & Forge`) rendering, zero `WorldDB` ref (`ADR-00... |
| 47 | `unit/ui/grand_sim_v2_end_to_end_ui_test.gd` | 3 | 359 | `MIGRATE_UI_CONTRACT` | **`U22`** -> `v2/apps/web/tests/v1_migrated_ui_observer_e2e.spec.ts` (`playwright`) | Phase 4 (Wave 4B): End-to-End UI Integration & Contract Test Suite for Living World Grand-Sim v2. |
| 48 | `unit/ui/item_lore_tooltip_test.gd` | 7 | 614 | `MIGRATE_UI_CONTRACT` | **`U10`** -> `v2/apps/web/tests/v1_migrated_ui_inventory_and_item_cards.test.ts` (`node --test`) | Unit tests for Act IX Provenance Lore UI tooltip wiring: - Loc.resolve_optional_data() in VI, EN, en_PSEUDO, fallback, and silent em... |
| 49 | `unit/ui/ledger_charts_and_biography_v2_test.gd` | 9 | 813 | `MIGRATE_UI_CONTRACT` | **`U08`** -> `v2/apps/web/tests/v1_migrated_ui_ledger_charts_and_lineage.test.ts` (`node --test`) | Phase 4 (Lane P4-B — Story S4.2) UI & contract test suite: - HistoricalChartCanvas + WorldLegendsWindow Tab 6 `"ledger"` (3 chart mo... |
| 50 | `unit/ui/map_lenses_v2_test.gd` | 8 | 841 | `MIGRATE_UI_CONTRACT` | **`U06`** -> `v2/apps/web/tests/v1_migrated_ui_god_mode_and_arcs.test.ts` (`node --test`) | Phase 4 (Lane P4-C — Story S4.3) automated verification for: 1. 4 New Grand-Sim v2 Strategic Map Lenses in `MapView` (`sect_realms`,... |
| 51 | `unit/ui/market_surplus_safety_test.gd` | 2 | 161 | `MIGRATE_UI_CONTRACT` | **`U15`** -> `v2/apps/web/tests/v1_migrated_ui_market_and_economy.test.ts` (`node --test`) | Regression test for MarketWindow.collect_common_t1_surplus() (Council P1 #3): Verifies safe T1 surplus bulk-sell preserves T1 combat... |
| 52 | `unit/ui/music_player_widget_test.gd` | 5 | 326 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave13_7b_audio.test.ts`, `v2/apps/web/tests/wave14_7b_vfx_audio.test.ts`, `v2/apps/web/tests/wave5_l6_matrix.spec.ts`, planned `v2/apps/web/tests/wave15_7b_vfx_audio.test.ts` (`RC15-7B-P2-03`) | `MusicPlayerWidget` track updates, skip/pause/volume/collapse, portal z-order, dismiss handlers, and locale switching are covered across v2 `7B` & L6 suites. |
| 53 | `unit/ui/npc_agency_ui_contract_test.gd` | 5 | 1126 | `MIGRATE_UI_CONTRACT` | **`U07`** -> `v2/apps/web/tests/v1_migrated_ui_observer_shortcuts_and_agency.test.ts` (`node --test`) | Dedicated Story 3.3 (`EPIC-OG-03`) UI Contract Suite: 1. `MapView` Traveler Overlay (`set_travelers`, `>= 32x32` hit rects, `AliveLa... |
| 54 | `unit/ui/observer_shortcuts_and_layout_test.gd` | 22 | 2533 | `MIGRATE_UI_CONTRACT` | **`U07`** -> `v2/apps/web/tests/v1_migrated_ui_observer_shortcuts_and_agency.test.ts` (`node --test`) | Regression suite for Story 1.4 (`EPIC-OG-01`): - Observer Mode keyboard & focus arbitration (`Ctrl+L` never hijacked by bare `L`, ba... |
| 55 | `unit/ui/observer_world_pulse_and_lenses_test.gd` | 6 | 1080 | `MIGRATE_UI_CONTRACT` | **`U06`** -> `v2/apps/web/tests/v1_migrated_ui_god_mode_and_arcs.test.ts` (`node --test`) | Regression suite for Observer World Pulse, Grand-Strategy Map Lenses, Watchlist/Spotlight layout, AliveLayer/MapView guardrails, and... |
| 56 | `unit/ui/public_doc_comments_and_ui_boundaries_test.gd` | 5 | 135 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (GDScript `##` doc-comment & `PREDELETE` lint) | Godot static scan for GDScript `##` doc comments, `DaoDoScreen` `PREDELETE` orphans, and `MapScreen` private-access boundaries. |
| 57 | `unit/ui/save_ui_hardening_test.gd` | 19 | 894 | `MIGRATE_UI_CONTRACT` | **`U02`** -> `v2/apps/web/tests/v1_migrated_ui_save_and_menu_hardening.test.ts` (`node --test`) | Unit tests for Slice 2B Wave 2 (Lane 5) — MapScreen, GameMenu & TerminalApp hardening (ADR-0006, ADR-0007, ADR-0011, ADR-0012; AC-SL... |
| 58 | `unit/ui/side_tree_view_test.gd` | 3 | 219 | `MIGRATE_UI_CONTRACT` | **`U13`** -> `v2/apps/web/tests/v1_migrated_ui_dao_do_and_ways.test.ts` (`node --test`) | Unit tests for SideTreeView (`src/ui/dao_do/side_tree_view.gd`, AC-4). |
| 59 | `unit/ui/spirit_stone_format_test.gd` | 4 | 167 | `MIGRATE_UI_CONTRACT` | **`U04`** -> `v2/apps/web/tests/v1_migrated_ui_l10n_format_and_glyphs.test.ts` (`node --test`) | Unit tests for Story m1-mk-009 AC-1 (market.md Rule 2, Formula F5, AC-MK-10a, AC-UX-MK-07): - Lossless F5 decompose_lt across all 13... |
| 60 | `unit/ui/terrain_view_test.gd` | 6 | 255 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave7_map_parity.test.ts`, `v2/apps/web/tests/wave13_7a_glsl_and_shaders.test.ts`, `v2/apps/web/tests/wave14_7a_map.test.ts`, planned `v2/apps/web/tests/wave15_7a_map.test.ts` (`RC15-7A-P3-03`) | Godot `TerrainView` raster/shader Control tests; superseded by v2 WebGL map terrain/GLSL ES 3.00 shader & `pow`/derivative hardening suites. |
| 61 | `unit/ui/test_cycle15_ui_polish.gd` | 6 | 382 | `MIGRATE_UI_CONTRACT` | **`U07`** -> `v2/apps/web/tests/v1_migrated_ui_observer_shortcuts_and_agency.test.ts` (`node --test`) | Cycle 15 — Lane C15-3: Observer UI Live Locale Refresh (`bare_en_in_vi=0`) & Visual/Portrait Polish tests. |
| 62 | `unit/ui/test_cycle4_ui_polish.gd` | 28 | 1870 | `MIGRATE_UI_CONTRACT` | **`U08`** -> `v2/apps/web/tests/v1_migrated_ui_ledger_charts_and_lineage.test.ts` (`node --test`) | Cycle 4 — Lane C4-A: UI, Observer Auto-Pause & God Mode Polish unit & contract tests. |
| 63 | `unit/ui/ui_abode_screen_test.gd` | 15 | 533 | `MIGRATE_UI_CONTRACT` | **`U11`** -> `v2/apps/web/tests/v1_migrated_ui_abode_refining_talismans.test.ts` (`node --test`) | AbodeScreen and FullScreenHost (design/ux/abode-screen.md): works' states in words (dormant; no level cap), the clamp lines, confirm... |
| 64 | `unit/ui/ui_achievements_test.gd` | 5 | 424 | `MIGRATE_UI_CONTRACT` | **`U18`** -> `v2/apps/web/tests/v1_migrated_ui_codex_rankings_wiki_finder.test.ts` (`node --test`) | Deterministic UI tests for Milestone 2 Achievements Story 005 (`m2-ach-005`): - AC-1: CodexWindow synthetic 11th Achievements (Thành... |
| 65 | `unit/ui/ui_action_router_wiring_test.gd` | 5 | 448 | `MIGRATE_UI_CONTRACT` | **`U01`** -> `v2/apps/web/tests/v1_migrated_ui_action_router_and_wire.test.ts` (`node --test`) | Wave C — Lane C4a verification: Live end-to-end wiring of `MapWindowRouter`, `MapScreen`, `FullScreenHost`, and `GameSession` |
| 66 | `unit/ui/ui_auction_house_test.gd` | 7 | 204 | `MIGRATE_UI_CONTRACT` | **`U16`** -> `v2/apps/web/tests/v1_migrated_ui_barter_and_auction.test.ts` (`node --test`) | AuctionHouse Skip-to-Starred deferred cancellation state machine tests (src/ui/windows/auction_house.gd). Verifies one-pass-per-unst... |
| 67 | `unit/ui/ui_audio_controller_test.gd` | 7 | 376 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/scripts/test-l10n-audio-units.mjs`, `v2/apps/web/tests/wave7_audio.test.ts`, `v2/apps/web/tests/wave7_audio_directors.test.ts`, `v2/apps/web/tests/wave7_audio_fades.test.ts`, `v2/apps/web/tests/wave13_7b_audio.test.ts` | 5-bus graph, limiter/glue compressor, `audio_config.json`, 9-pool `MusicDirector` gap=5/priority/crossfades, `AudioCueRouter`, and 5-pool `AmbienceDirector` A/B rotation are fully covered in v2. |
| 68 | `unit/ui/ui_audio_music_and_foley_test.gd` | 8 | 815 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave7_audio.test.ts`, `v2/apps/web/tests/wave7_audio_directors.test.ts`, `v2/apps/web/tests/wave7_audio_fades.test.ts`, `v2/apps/web/tests/wave13_7b_audio.test.ts`, `v2/apps/web/tests/wave14_7b_vfx_audio.test.ts`, planned `v2/apps/web/tests/wave15_7b_vfx_audio.test.ts` (`RC15-7B-P1-02`) | All 67 music tracks across 9 pools & 7 Great Sects, war/calamity/stinger routing, 37 non-combat SFX & 5 ambience pools (12 `.ogg`), and fight/pause ducking are covered in v2. |
| 69 | `unit/ui/ui_bubble_model_test.gd` | 12 | 155 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave13_7a_input_and_context.test.ts`, `v2/apps/web/tests/wave7_map_parity.test.ts` | Godot-only `BubbleModel` radial action-bubble collision layout; v2 deliberately replaced map action bubbles with `MapContextMenu`, `PlacesPanelOverlay`, and `map_markers.ts`/`map_label_layout.ts`. |
| 70 | `unit/ui/ui_build_preflight_test.gd` | 6 | 430 | `MIGRATE_UI_CONTRACT` | **`U09`** -> `v2/apps/web/tests/v1_migrated_ui_character_and_buildcraft.test.ts` (`node --test`) | Sprint 5 Tier 4 In-Game Build Sheet Pre-Flight UI (E7, E8, E9, E10): verifies BuildPreflightAnalyzer across synthetic fixtures + liv... |
| 71 | `unit/ui/ui_buildcraft_breakthrough_and_beasts_test.gd` | 7 | 783 | `MIGRATE_UI_CONTRACT` | **`U09`** -> `v2/apps/web/tests/v1_migrated_ui_character_and_buildcraft.test.ts` (`node --test`) | Wave 3 Lane W3-B — Gameplay & Game Feel Polish Campaign R2 UI verification: 1. Unified Breakthrough Confirmation (`Tĩnh Thất`, `Hộ P... |
| 72 | `unit/ui/ui_buildcraft_views_test.gd` | 9 | 810 | `MIGRATE_UI_CONTRACT` | **`U09`** -> `v2/apps/web/tests/v1_migrated_ui_character_and_buildcraft.test.ts` (`node --test`) | Wave C — Lane C2 Buildcraft, Đạo Đồ, Ways, Formation & Character UI verification: (a) `not_run` out-of-fight badge, leaf-respec copy... |
| 73 | `unit/ui/ui_button_press_feedback_test.gd` | 4 | 97 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/src/theme/rosewood.css`, `v2/apps/web/tests/wave5_l6_matrix.spec.ts` | Godot `Control.pivot_offset`/`scale=0.97` Tween press helper (`ButtonPressFeedback`); v2 uses native CSS `:active` transitions and `prefers-reduced-motion`. |
| 74 | `unit/ui/ui_character_window_test.gd` | 42 | 1071 | `MIGRATE_UI_CONTRACT` | **`U09`** -> `v2/apps/web/tests/v1_migrated_ui_character_and_buildcraft.test.ts` (`node --test`) | CharacterWindow (design/ux/character-sheet.md): built from a GameQuery.character-shaped view, eleven sections in order, a Change but... |
| 75 | `unit/ui/ui_craft_abode_and_refining_test.gd` | 7 | 816 | `MIGRATE_UI_CONTRACT` | **`U11`** -> `v2/apps/web/tests/v1_migrated_ui_abode_refining_talismans.test.ts` (`node --test`) | Wave 3 Lane W3-D verification for 2026-12-14 Gameplay & Game Feel Polish Campaign: - RefiningWindow: Tab 2-3 compact build_delta rib... |
| 76 | `unit/ui/ui_dao_do_mastery_test.gd` | 7 | 826 | `MIGRATE_UI_CONTRACT` | **`U13`** -> `v2/apps/web/tests/v1_migrated_ui_dao_do_and_ways.test.ts` (`node --test`) | Unit & UI integration suite for Expansion 3 Lane M4 (Đạo Đồ Cluster Mastery Canvas Sigils, Mastery Picker Popover UI, Toolbar Master... |
| 77 | `unit/ui/ui_dao_do_poe_vfx_test.gd` | 9 | 573 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave7_fight_vfx.test.ts`, `v2/apps/web/tests/wave13_7b_glsl_dao_fx.test.ts`, `v2/apps/web/tests/wave14_7b_vfx_audio.test.ts`, `v2/apps/web/tests/wave3_dao_do.spec.ts`, planned `v2/apps/web/tests/wave15_7b_vfx_audio.test.ts` (`RC15-7B-P2-02`, `P3-01`) | 60-halo WebP catalog, 256 px RSS-diet LRU, sheet-3-first order, astrolabe sky shader, motif arcs, zero idle frames on pan, and 30-cycle `ResourceScope` leak checks are covered in v2. |
| 78 | `unit/ui/ui_dao_do_test.gd` | 30 | 1217 | `MIGRATE_UI_CONTRACT` | **`U13`** -> `v2/apps/web/tests/v1_migrated_ui_dao_do_and_ways.test.ts` (`node --test`) | DaoDoCanvas and DaoDoScreen (design/ux/dao-do-view.md): the v5 map loads whole, clusters get the viewer's stat families, off-screen... |
| 79 | `unit/ui/ui_debug_console_test.gd` | 14 | 1205 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot Backtick `DebugConsole` dev showcase) | Godot Backtick `DebugConsole` (`fight dummy`/`clash`/`variety`/`polish` dev showcase & Tab autocomplete); v2 replaced DebugConsole with `GodModeDrawer` + `DevStrip` + `sim-cli`. |
| 80 | `unit/ui/ui_domain_windows_parity_test.gd` | 16 | 1672 | `MIGRATE_UI_CONTRACT` | **`U17`** -> `v2/apps/web/tests/v1_migrated_ui_sect_quests_social_parity.test.ts` (`node --test`) | Wave C — Lane C3b unit tests covering all 8 updated Domain Windows: (a) SectWindow: Scripture Pavilion, Sect Treasury, Rule 28 tong_... |
| 81 | `unit/ui/ui_economy_auctions_and_barter_test.gd` | 5 | 636 | `MIGRATE_UI_CONTRACT` | **`U16`** -> `v2/apps/web/tests/v1_migrated_ui_barter_and_auction.test.ts` (`node --test`) | Wave 3 Lane W3-C unit test suite (`auction_house.gd`, `barter_window.gd`, `economy_window.gd`, `market_window.gd`): |
| 82 | `unit/ui/ui_esc_router_test.gd` | 19 | 370 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/scripts/test-shell-units.mjs` (`40,960`-row truth table), `v2/apps/web/tests/wave13_8a_input_esc_shell.test.ts`, `v2/apps/web/tests/wave14_8a_shell_overlays.test.ts`, `v2/apps/web/tests/wave5_l6_matrix.spec.ts`, planned `v2/apps/web/tests/wave15_8a_settings_hotkeys.test.ts` (`RC15-8A-P1-08`) | Exhaustively exceeded by v2's `40,960`-row `EscRouter` truth-table parity test against `esc_router_truth.json` plus popover/modal/IME/F1-Wiki Esc integration checks. |
| 83 | `unit/ui/ui_fight_autopsy_and_war_room_test.gd` | 7 | 839 | `MIGRATE_UI_CONTRACT` | **`U14`** -> `v2/apps/web/tests/v1_migrated_ui_fight_log_and_autopsy.test.ts` (`node --test`) | Wave C — Lane C1 (Combat Autopsy, Foreseen War Room & Live Combat Readability UI) tests: (a) 2-Tab Post-Fight Autopsy Scorecard rend... |
| 84 | `unit/ui/ui_fight_duel_scroll_test.gd` | 9 | 686 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave3_fight.spec.ts`, `v2/apps/web/tests/wave7_fight_vfx.test.ts`, `v2/apps/web/tests/wave13_7b_fight_safety.test.ts`, `v2/apps/web/tests/wave13_8b_fight_daodo_l10n_esc.test.ts`, `v2/apps/web/tests/wave14_7b_vfx_audio.test.ts`, `v2/apps/web/tests/wave5_l6_matrix.spec.ts` | Godot `vfx_anchors` z-order & mirrored 2-column DuelScroll Control layout; v2 Fight P4a WebGL stage, 17 GLSL shaders, 0.5x/1x/2x/4x speed hotkeys, heal popups, and bilingual 720p/1080p layout are covered in v2. |
| 85 | `unit/ui/ui_fight_hud_telegraphs_test.gd` | 9 | 465 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave3_fight.spec.ts`, `v2/apps/web/tests/wave5_l6_matrix.spec.ts`, `v2/apps/web/tests/wave14_7b_vfx_audio.test.ts` | Godot custom-drawn `FightStatBar` anchor/pixel checks & Godot-only Dipper reticle Control geometry; v2 720p zero-overflow, WCAG contrast, `reducedMotion`, and `FightVitalsHeader`/`FightBottomTrays` layout are verified by L6 & Fight specs. |
| 86 | `unit/ui/ui_fight_log_test.gd` | 36 | 1524 | `MIGRATE_UI_CONTRACT` | **`U14`** -> `v2/apps/web/tests/v1_migrated_ui_fight_log_and_autopsy.test.ts` (`node --test`) | FightLog (design/ux/interaction-patterns.md "Log list"; design/ux/fight-screen.md "Fight log"): Summary entries join an art's firing... |
| 87 | `unit/ui/ui_fight_playback_test.gd` | 15 | 773 | `MIGRATE_UI_CONTRACT` | **`U14`** -> `v2/apps/web/tests/v1_migrated_ui_fight_log_and_autopsy.test.ts` (`node --test`) | FightPlayback (design/ux/fight-screen.md, Data Requirements) + Combat Ergonomics & Weapon Choreography: the fight screen's picture a... |
| 88 | `unit/ui/ui_focus_comparison_test.gd` | 7 | 304 | `MIGRATE_UI_CONTRACT` | **`U03`** -> `v2/apps/web/tests/v1_migrated_ui_hud_turn_and_guidance.test.ts` (`node --test`) | FocusComparison modal (design/ux/hud.md, element 29): Rosewood & Brass modal chrome, recessed parchment cards with sepia hairlines,... |
| 89 | `unit/ui/ui_frontend_rule_test.gd` | 3 | 244 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/tests/sim-oracle-tests/tests/dag_purity.rs`, `@ttd/bridge-types` + `tsc --noEmit` | Godot static GDScript grep enforcing `GameSession` `## Action.` allowlist; v2 enforces UI↔Sim separation via typed `Command`/`WireRequest` IPC. |
| 90 | `unit/ui/ui_game_menu_test.gd` | 20 | 456 | `MIGRATE_UI_CONTRACT` | **`U02`** -> `v2/apps/web/tests/v1_migrated_ui_save_and_menu_hardening.test.ts` (`node --test`) | GameMenu and PlayerSettings (design/ux/game-menu.md): pages, Esc steps, confirm-in-place quit / load / overwrite, the settings-only... |
| 91 | `unit/ui/ui_hud_readouts_test.gd` | 12 | 135 | `MIGRATE_UI_CONTRACT` | **`U03`** -> `v2/apps/web/tests/v1_migrated_ui_hud_turn_and_guidance.test.ts` (`node --test`) | HudReadouts (design/ux/hud.md, HUD Element Specifications 2, 9, 10): pure formatting of the always-on readouts, DI Loc purity, and m... |
| 92 | `unit/ui/ui_interact_tab_test.gd` | 4 | 253 | `MIGRATE_UI_CONTRACT` | **`U09`** -> `v2/apps/web/tests/v1_migrated_ui_character_and_buildcraft.test.ts` (`node --test`) | Wave 3 UI tests for NPC Interaction & Dialogue (#30) + 19 Trait verb: hooks (AC-NI-27): verifies all 4 verb groups, zero "Coming lat... |
| 93 | `unit/ui/ui_inventory_window_test.gd` | 27 | 595 | `MIGRATE_UI_CONTRACT` | **`U10`** -> `v2/apps/web/tests/v1_migrated_ui_inventory_and_item_cards.test.ts` (`node --test`) | InventoryWindow (design/ux/inventory.md): kind sections in order, equipped first, the rarity word, search that dims non-matches with... |
| 94 | `unit/ui/ui_item_card_test.gd` | 8 | 484 | `MIGRATE_UI_CONTRACT` | **`U10`** -> `v2/apps/web/tests/v1_migrated_ui_inventory_and_item_cards.test.ts` (`node --test`) | UI tests for PoE2-style ARPG item cards: ItemCardView, TooltipLayer item_card branch, InventoryWindow Selected pane + tooltips, Char... |
| 95 | `unit/ui/ui_item_icons_test.gd` | 10 | 118 | `MIGRATE_UI_CONTRACT` | **`U05`** -> `v2/apps/web/tests/v1_migrated_ui_assets_portraits_icons.test.ts` (`node --test`) | Item icons (tools/asset-pipeline/icons/gen_item_icons.py): every item template the factory makes has its painted icon, a named legen... |
| 96 | `unit/ui/ui_layout_and_reset_regressions_test.gd` | 18 | 1207 | `MIGRATE_UI_CONTRACT` | **`U01`** -> `v2/apps/web/tests/v1_migrated_ui_action_router_and_wire.test.ts` (`node --test`) | Regression tests for Wave A Lane A3 bugfixes: BUG-0025, BUG-0026, BUG-0027, BUG-0028, BUG-0029, BUG-0031, |
| 97 | `unit/ui/ui_link_style_test.gd` | 5 | 61 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/scripts/test-l10n-audio-units.mjs`, `v2/apps/web/src/theme/rosewood.css` | Godot `LinkButton`/`Label` custom underline draw helper (`link_style.gd`); v2 uses `EntityLink.tsx`, `markup.ts` AST (`parseMarkup`/`extractMarkupLinks`), and CSS `.ttd-tooltip-link`. |
| 98 | `unit/ui/ui_map_alive_test.gd` | 15 | 431 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave7_map_parity.test.ts`, `v2/apps/web/tests/wave13_7a_glsl_and_shaders.test.ts`, `v2/apps/web/tests/wave13_7a_lenses_margins_labels.test.ts`, `v2/apps/web/tests/wave14_7a_map.test.ts` | Map alive-layer clock, `reducedMotion` freeze & smoke hiding, chimney smoke config, winter hue shift, dashed/double borders, and relayout sync are covered in v2 `7A` suites. |
| 99 | `unit/ui/ui_map_atmosphere_vfx_test.gd` | 11 | 740 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave7_map_parity.test.ts`, `v2/apps/web/tests/wave13_7a_glsl_and_shaders.test.ts`, `v2/apps/web/tests/wave14_7a_map.test.ts`, planned `v2/apps/web/tests/wave15_7a_map.test.ts` (`RC15-7A-P3-02`, `P3-03`) | Flowing silk-ribbon Qi essence weave shader, 10-element below-label motes, cloud wisps, landmark rings, travel/season ink ripples, and `z = 0` depth ordering are covered in v2 `7A` suites. |
| 100 | `unit/ui/ui_map_context_menu_test.gd` | 8 | 727 | `MIGRATE_UI_CONTRACT` | **`U19`** -> `v2/apps/web/tests/v1_migrated_ui_places_provinces_projects.test.ts` (`node --test`) | Tests for per-biome tile art pool (PortraitPicker), pure read-only GameQuery.tile_land_details + regions holder_id, MapView right-cl... |
| 101 | `unit/ui/ui_map_lenses_and_seclusion_test.gd` | 12 | 660 | `MIGRATE_UI_CONTRACT` | **`U01`** -> `v2/apps/web/tests/v1_migrated_ui_action_router_and_wire.test.ts` (`node --test`) | Wave 3 Lane W3-A verification for 2026-12-14 Gameplay & Game Feel Polish Campaign: 1. First Steps elapsed_seasons < 12 gate, fronten... |
| 102 | `unit/ui/ui_map_lenses_and_turn_wiring_test.gd` | 6 | 728 | `MIGRATE_UI_CONTRACT` | **`U01`** -> `v2/apps/web/tests/v1_migrated_ui_action_router_and_wire.test.ts` (`node --test`) | Wave C — Lane C3a verification: (a) TurnController "way_glimpse" localized label & Safest Roads posture dispatch |
| 103 | `unit/ui/ui_map_zoom_test.gd` | 47 | 1852 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave7_map_parity.test.ts`, `v2/apps/web/tests/wave13_7a_lenses_margins_labels.test.ts`, `v2/apps/web/tests/wave13_7a_progressive_cache.test.ts`, `v2/apps/web/tests/wave14_7a_map.test.ts`, `v2/apps/web/tests/wave2_map_shell.spec.ts` | Map zoom bounds/glide/reducedMotion, political borders, province-line zoom transitions, `paper_hi` chunk streaming, 7 great-sect label layout at 720p/1080p/1440p, and pixel picking are covered in v2 `7A` & `wave2_map_shell`. |
| 104 | `unit/ui/ui_motion_test.gd` | 9 | 116 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/src/theme/rosewood.css`, `v2/apps/web/tests/wave13_7b_fight_safety.test.ts`, `v2/apps/web/tests/wave14_7a_map.test.ts`, `v2/apps/web/tests/wave14_7b_vfx_audio.test.ts` | Godot `UiMotion` cubic-bezier `Tween` custom interpolator; v2 uses native CSS `cubic-bezier` transitions + `reduced_motion` instantaneous snapping. |
| 105 | `unit/ui/ui_no_builtin_tooltips_test.gd` | 2 | 118 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/scripts/test-tooltip-units.mjs`, `v2/apps/web/tests/wave13_8a_portals_alerts_tooltip.test.ts`, `v2/apps/web/tests/wave14_8a_shell_overlays.test.ts`, planned `v2/apps/web/tests/wave15_8a_shell_overlays.test.ts` | Godot static grep banning `Control.tooltip_text`/`_make_custom_tooltip`; v2 routes tooltips exclusively through `TooltipLayer` + `WindowTooltipPortal`. |
| 106 | `unit/ui/ui_non_combat_vfx_test.gd` | 12 | 827 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave7_fight_vfx.test.ts`, `v2/apps/web/tests/wave13_7b_glsl_dao_fx.test.ts`, `v2/apps/web/tests/wave14_7b_vfx_audio.test.ts`, `v2/apps/web/tests/wave4_windows_2b.spec.ts`, `v2/apps/web/tests/wave5_l6_matrix.spec.ts`, planned `v2/apps/web/tests/wave15_7b_vfx_audio.test.ts` (`RC15-7B-P2-05`) | All 11 non-combat screen cues, 7 real flipbooks, storm sky, `<= 3 flash/s` photosensitive cap (including `succession` `flashClass: true`), `reducedMotion`, and zero orphans are covered in v2. |
| 107 | `unit/ui/ui_outliner_test.gd` | 10 | 153 | `MIGRATE_UI_CONTRACT` | **`U03`** -> `v2/apps/web/tests/v1_migrated_ui_hud_turn_and_guidance.test.ts` (`node --test`) | OutlinerPanel and OutlinerPins (design/ux/outliner.md): pinned people with their place and band, "died", the empty line, places with... |
| 108 | `unit/ui/ui_perk_picker_and_fate_test.gd` | 5 | 480 | `MIGRATE_UI_CONTRACT` | **`U09`** -> `v2/apps/web/tests/v1_migrated_ui_character_and_buildcraft.test.ts` (`node --test`) | Unit & Integration tests for Milestone 2 Progression Edges Story 006 (`m2-pe-006`): - AC-1: Character Sheet *Fate & life* tab Pillar... |
| 109 | `unit/ui/ui_placeholder_art_test.gd` | 3 | 26 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/tests/wave4_windows_2b.spec.ts`, `v2/apps/web/tests/wave5_l6_matrix.spec.ts` | 25-LOC Godot `PlaceholderArt` canvas-stripe Control test; v2 `PlaceholderArt.tsx`/`IllustratedFrame.tsx` are rendered and verified across L6 matrix & Wave 4 specs. |
| 110 | `unit/ui/ui_places_panel_test.gd` | 10 | 459 | `MIGRATE_UI_CONTRACT` | **`U19`** -> `v2/apps/web/tests/v1_migrated_ui_places_provinces_projects.test.ts` (`node --test`) | PlacesPanel (Rosewood & Brass place browser): zero unresolved route ellipsis strings, quick filter chips (All / Seats / Towns / Mark... |
| 111 | `unit/ui/ui_portraits_test.gd` | 6 | 210 | `MIGRATE_UI_CONTRACT` | **`U05`** -> `v2/apps/web/tests/v1_migrated_ui_assets_portraits_icons.test.ts` (`node --test`) | Portraits (user decision 2026-11-24 "Set + special characters"; tools/asset-pipeline/portraits/gen_portraits.py): every bucket the g... |
| 112 | `unit/ui/ui_province_panel_test.gd` | 25 | 652 | `MIGRATE_UI_CONTRACT` | **`U19`** -> `v2/apps/web/tests/v1_migrated_ui_places_provinces_projects.test.ts` (`node --test`) | The province window (design/ux/province-panel.md, draft; in the window host since 2026-11-24) and the map's province lookup (Provinc... |
| 113 | `unit/ui/ui_quests_news_event_test.gd` | 5 | 296 | `MIGRATE_UI_CONTRACT` | **`U17`** -> `v2/apps/web/tests/v1_migrated_ui_sect_quests_social_parity.test.ts` (`node --test`) | Wave 4 UI unit tests for Event Engine (#23) & Template Quests (#31): - ui_windows.json enables quests (J) & news (N) with widths |
| 114 | `unit/ui/ui_rankings_window_test.gd` | 21 | 792 | `MIGRATE_UI_CONTRACT` | **`U18`** -> `v2/apps/web/tests/v1_migrated_ui_codex_rankings_wiki_finder.test.ts` (`node --test`) | RankingsWindow (design/ux/rankings.md): the top rows, gap rows, the rows around the player, the player's marked row, search across h... |
| 115 | `unit/ui/ui_refining_window_test.gd` | 8 | 780 | `MIGRATE_UI_CONTRACT` | **`U11`** -> `v2/apps/web/tests/v1_migrated_ui_abode_refining_talismans.test.ts` (`node --test`) | Unit tests for Story 007 (m1-ar-007): RefiningWindow 4-tab workbench, Pillar 2 live previews, W4 Commission gates, two lock regimes,... |
| 116 | `unit/ui/ui_relationships_window_test.gd` | 9 | 132 | `MIGRATE_UI_CONTRACT` | **`U17`** -> `v2/apps/web/tests/v1_migrated_ui_sect_quests_social_parity.test.ts` (`node --test`) | RelationshipsWindow (design/ux/relationships-page.md): groups in order, soft slots and the eviction line, both directions of an enmi... |
| 117 | `unit/ui/ui_rosewood_theme_test.gd` | 8 | 167 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/src/theme/rosewood.css`, `v2/apps/web/tests/wave5_l6_matrix.spec.ts`, planned `v2/apps/web/tests/wave15_8a_settings_hotkeys.test.ts` (`RC15-8A-P1-01`, `P1-07`) | Godot `StyleBoxTexture` nine-slice margins & `PopupMenu` radio/check icons; v2 uses CSS custom properties & rosewood kit tokens verified by L6 matrix & Wave 15 `8A`. |
| 118 | `unit/ui/ui_scale_rule_test.gd` | 8 | 206 | `MIGRATE_UI_CONTRACT` | **`U20`** -> `v2/apps/web/tests/v1_migrated_ui_scale_and_responsive.spec.ts` (`playwright`) | UiScale (design/ux/hud.md, Platform Adaptation: Scaling rule): the automatic factor, the UI scale cap per window and the effective s... |
| 119 | `unit/ui/ui_sect_window_test.gd` | 15 | 396 | `MIGRATE_UI_CONTRACT` | **`U17`** -> `v2/apps/web/tests/v1_migrated_ui_sect_quests_social_parity.test.ts` (`node --test`) | SectWindow (design/ux/sect-window.md): the member view's ladder and gate checklist, Promote only when met and only on confirm, the d... |
| 120 | `unit/ui/ui_symbols_test.gd` | 10 | 331 | `MIGRATE_UI_CONTRACT` | **`U05`** -> `v2/apps/web/tests/v1_migrated_ui_assets_portraits_icons.test.ts` (`node --test`) | Unit tests for Wave 0A: UiSymbols registry & BBCode expansion, RosewoodTheme 64x64 element icons & ornament styleboxes, safe WindowU... |
| 121 | `unit/ui/ui_talisman_screen_test.gd` | 5 | 285 | `MIGRATE_UI_CONTRACT` | **`U11`** -> `v2/apps/web/tests/v1_migrated_ui_abode_refining_talismans.test.ts` (`node --test`) | Unit tests for TalismanScreen & QueryTalismans Round-2 regressions: - Codex P2-14: active selected template row disables right-hand... |
| 122 | `unit/ui/ui_talisman_touchpoints_test.gd` | 9 | 600 | `MIGRATE_UI_CONTRACT` | **`U11`** -> `v2/apps/web/tests/v1_migrated_ui_abode_refining_talismans.test.ts` (`node --test`) | Unit tests for M1 Talismans Story 008 (m1-tl-008): Cross-Screen Talisman Touchpoints UI. Verifies AC-1 (CombatTab C1-C5 pouch/inspec... |
| 123 | `unit/ui/ui_text_panel_test.gd` | 17 | 949 | `MIGRATE_UI_CONTRACT` | **`U19`** -> `v2/apps/web/tests/v1_migrated_ui_places_provinces_projects.test.ts` (`node --test`) | TextPanel (Rosewood & Brass illustrated Z6 panel): verifies Place Details (hero banner, brass cartouche fallback, recessed parchment... |
| 124 | `unit/ui/ui_title_screen_and_settings_test.gd` | 5 | 492 | `MIGRATE_UI_CONTRACT` | **`U02`** -> `v2/apps/web/tests/v1_migrated_ui_save_and_menu_hardening.test.ts` (`node --test`) | Stage 3A Front Door, Ergonomics, Accessibility & Succession Chrome tests (`MP-10`, `MP-12`, `MP-20`, `MP-33`). Verifies Title Screen... |
| 125 | `unit/ui/ui_tooltip_chain_test.gd` | 21 | 234 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/scripts/test-tooltip-units.mjs`, `v2/apps/web/tests/wave13_8a_portals_alerts_tooltip.test.ts`, `v2/apps/web/tests/wave14_8a_shell_overlays.test.ts`, `v2/apps/web/tests/wave2_map_shell.spec.ts` | All 21 `TooltipChain` state-machine assertions (0.3s delay, 0.5s warm window, cold reset on `closeAll()`, nested delay, 1.0s lock timer, middle/left lock, outside-click consume, `depth_max=5->wiki`, keyboard open/Esc unwind, `sourceGone`) are 1:1 covered in v2. |
| 126 | `unit/ui/ui_tooltip_layer_test.gd` | 21 | 875 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/scripts/test-l10n-audio-units.mjs`, `v2/apps/web/scripts/test-tooltip-units.mjs`, `v2/apps/web/tests/wave13_8a_portals_alerts_tooltip.test.ts`, `v2/apps/web/tests/wave14_8a_shell_overlays.test.ts`, planned `v2/apps/web/tests/wave15_8a_shell_overlays.test.ts` (`RC15-8A-P1-10`) | Markup parsing, `computeCardPosition` clamping/narrow-cascade/L2->L0 anti-overlap/`avoidRects`, top-bar safe Y, loading placeholders, drawer-change close, and dedup cache invalidation are covered in v2. |
| 127 | `unit/ui/ui_trade_goods_views_test.gd` | 8 | 688 | `MIGRATE_UI_CONTRACT` | **`U15`** -> `v2/apps/web/tests/v1_migrated_ui_market_and_economy.test.ts` (`node --test`) | Lane 2A unit tests: ProvinceWindow & MarketWindow backgroundless trade-good icon integration. Verifies transparent RGBA trade-good c... |
| 128 | `unit/ui/ui_turn_controller_test.gd` | 16 | 353 | `MIGRATE_UI_CONTRACT` | **`U03`** -> `v2/apps/web/tests/v1_migrated_ui_hud_turn_and_guidance.test.ts` (`node --test`) | TurnController (design/ux/hud.md, The turn): the End turn gate, the label precedence and the default-focus fallback, against a fake... |
| 129 | `unit/ui/ui_way_icons_and_primitives_test.gd` | 9 | 362 | `MIGRATE_UI_CONTRACT` | **`U05`** -> `v2/apps/web/tests/v1_migrated_ui_assets_portraits_icons.test.ts` (`node --test`) | Unit tests for UI/UX Wave 1, Lane 1C: - `DaoWayIcons` 4-tier painted medallion cascade across all 301 Dao Ways (`R-8` / Art Bible §7... |
| 130 | `unit/ui/ui_wiki_test.gd` | 9 | 147 | `MIGRATE_UI_CONTRACT` | **`U18`** -> `v2/apps/web/tests/v1_migrated_ui_codex_rankings_wiki_finder.test.ts` (`node --test`) | WikiData and WikiWindow (design/ux/wiki.md): the index counts match the data, a trait entry shows its boons and costs, highlighted w... |
| 131 | `unit/ui/ui_window_host_test.gd` | 18 | 411 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Superseded) | `v2/apps/web/scripts/test-shell-units.mjs`, `v2/apps/web/tests/wave3_windows.spec.ts`, `v2/apps/web/tests/wave4_windows_2a.spec.ts`, `v2/apps/web/tests/wave5_l6_matrix.spec.ts`, planned `v2/apps/web/tests/wave15_8a_shell_overlays.test.ts` (`RC15-8A-P2-04`) | `WindowHost` 20-entry history cap, back/forward + scroll restore, forward branch drop, `isBusy` retention, `FullScreenHost` F1 Wiki suspend/resume & confirm unwind, and nav shortcuts are fully covered in v2. |
| 132 | `unit/ui/ui_world_sect_and_social_test.gd` | 10 | 756 | `MIGRATE_UI_CONTRACT` | **`U17`** -> `v2/apps/web/tests/v1_migrated_ui_sect_quests_social_parity.test.ts` (`node --test`) | Wave 3 Lane W3-E unit tests for Gameplay & Game Feel Polish Campaign (2026-12-14): - SectWindow: tong_chu Sovereign Steering, dial b... |
| 133 | `unit/ui/zh_cn_locale_switch_test.gd` | 7 | 504 | `MIGRATE_UI_CONTRACT` | **`U04`** -> `v2/apps/web/tests/v1_migrated_ui_l10n_format_and_glyphs.test.ts` (`node --test`) | Unit & live-switch tests verifying Simplified Chinese (zh_CN) runtime wiring: - l10n_config.json enabled_locales includes "zh_CN" al... |
| 134 | `unit/world/native_dao_do_tree_parity_test.gd` | 5 | 664 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot C++17 `NativeDaoDoTree` GDExtension) | Godot C++17 `NativeDaoDoTree` vs GDScript adapter parity & microbench; v2 has one pure-Rust `DaoDoTree`. |
| 135 | `unit/world/npc_agency_native_parity_test.gd` | 11 | 1610 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/crates/sim-session/tests/step_replay_oracle.rs` | Godot C++17 `world_core` NPC agency/travel vs GDScript parity; v2 has one pure-Rust `sim-story`/`sim-world`. |
| 136 | `unit/world/observer_throughput_cache_test.gd` | 7 | 339 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot GDScript `FighterCompiler` cache) | Godot GDScript `FighterCompiler` profile/stride-4 invalidation cache; Godot-only runtime caching layer. |
| 137 | `unit/world/s8_fast_cache_parity_test.gd` | 10 | 815 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot GDScript `S8FastCache` / `WorldPruningIndex`) | Godot GDScript `S8FastCache` & weakref in-place dictionary invalidation cache. |
| 138 | `unit/world/world_core_bounds_and_safety_test.gd` | 7 | 773 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot C++17 `world_core` GDExtension FFI bounds) | Godot C++17 GDExtension buffer bounds & concurrent FFI safety checks. |
| 139 | `unit/world/world_core_native_parity_test.gd` | 7 | 1647 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/crates/sim-session/tests/step_replay_oracle.rs` | Godot C++17 `world_core` GDExtension vs GDScript parity; v2 runs single pure-Rust `sim-world`. |
| 140 | `unit/world/world_db_encapsulation_and_peek_test.gd` | 5 | 403 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | `v2/tests/sim-oracle-tests/tests/dag_purity.rs` | Godot static GDScript grep for external `WorldDB._*` private access and SoA cache purity; enforced by Rust visibility. |
| 141 | `unit/world/world_db_soa_test.gd` | 8 | 682 | `SKIP_GODOT_ONLY_OR_SUPERSEDED` (Godot-Only) | N/A (Godot GDScript `PackedInt32Array` SoA mirror) | Godot GDScript `WorldDB` SoA mirror and deferred age writeback cache; v2 uses typed Rust `WorldDb` tables. |

## 4. Recommended Wave 15 Execution Sequence (Post-`S2b`, Zero-Overlap Parallel Lanes)

Execute all **22** target files immediately after Wave 15 `S2b` (`7A`/`7B`/`8A`/`8B`/`8C` M4 fixes + `wave15_*.test.ts` green) across **5 parallel worker lanes** with zero shared write paths:

1. **Lane UI-W15-A (Shell, Wire, Save, HUD, L10n & Assets — Pure `node --test`)**: `U01`, `U02`, `U03`, `U04`, `U05` (~2,690 LOC across 5 files; zero Playwright startup cost).
2. **Lane UI-W15-B (Grand-Sim v2 Observer, God Mode, Arcs, Agency, Charts & Lineage — Pure `node --test`)**: `U06`, `U07`, `U08` (~1,620 LOC across 3 files).
3. **Lane UI-W15-C (Core Cultivation, Inventory, Craft, Beasts, Tribulation, Đạo Đồ & Fight — Pure `node --test`)**: `U09`, `U10`, `U11`, `U12`, `U13`, `U14` (~3,190 LOC across 6 files).
4. **Lane UI-W15-D (World, Economy, Trade, Sect, Quests, Social, Codex, Rankings, Wiki, Finder & Places — Pure `node --test`)**: `U15`, `U16`, `U17`, `U18`, `U19` (~2,660 LOC across 5 files).
5. **Lane UI-W15-E (Real Browser DOM/CSS/WASM E2E — Serial Playwright Gate)**: `U20` (UI scale `75%..150%` & responsive drawer widths), `U21` (8-season live WASM multi-turn soak + locale `sim_hash` invariance), `U22` (Grand-Sim v2 Observer/God Mode E2E layout & shortcut arbitration) (~1,420 LOC across 3 specs).

> **Gate Discipline**: Any assertion in `U01`–`U22` that fails against live `v2/apps/web/src/**` after `S2b` exposes either a missing frontend wire/formatter behavior or a genuine v1->v2 parity drift — triage and fix the v2 source (or log a tracked follow-up RC) before relaxing any v1 behavioral invariant.
