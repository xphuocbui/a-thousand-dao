RAW_INPUT: P0=21 P1=116 P2=107 P3=46
ROOT_CAUSES: P0=8 P1=47 P2=45 P3=18 FALSE_POSITIVES=3 DUPLICATES_MERGED=169

# Round 6 Root-Cause Interrogation & Consolidation — Lane `RC6_08` (Web UI & 24 Windows / 42 Screens)

- **Conservation Check:** `RAW_INPUT (21 + 116 + 107 + 46 = 290)` === `ROOT_CAUSES (8 + 47 + 45 + 18 = 118)` + `FALSE_POSITIVES (3)` + `DUPLICATES_MERGED (169)` = **`290`** (`0` dropped, `0` double-counted).
- **Breakdown:** `118` verified root causes = **`103` Web UI `RC608-*`** (`8A=51`, `8B=29`, `8C=23`) + **`15` Cross-Crate-Only `XCR-*`** (`1A`/`3`/`4`/`5A`/`5B`/`5C`/`6`/`L10n-Batch`/`Art`).
- **Scope:** `v2/apps/web/index.html`, `v2/apps/web/src/{App.tsx,main.tsx,vite-env.d.ts,client/**,l10n/**,theme/**,ui/**}` (strictly excluding `MapFloatingLabels.tsx`, `MapLensPopover.tsx`, `MapBottomBar.tsx`, `MapContextMenu.tsx` owned by `RC6_07` / `7A`), and `v2/apps/web/scripts/smoke_3browser_*.mjs`.
- **Sources Interrogated (16 reports, 290 raw items):**
  - **Primary (8 reports, 228 raw):** `R6_N17` (20), `R6_H17` (28), `R6_N18` (27), `R6_H18` (39), `R6_N19` (23), `R6_H19` (35), `R6_N20` (25), `R6_H20` (31).
  - **Cross-Cutting Web UI Slices (8 reports, 62 raw):** `R6_X04` (27 of 29; excl. pure-Desktop `P1-02`, `P1-13`), `R6_X01` (7 of 14: `01,04,05,06,09,10,11`), `R6_N01` (12 of 16: `01,02,03,04,06,07,08,09,10,11,13,14`), `R6_H01` (3 of 16: `P1-1,P1-4,P2-2`), `R6_N14` (4 of 12: `F4,F5,F7,F9`), `R6_H14` (6 of 30: `P1-1,P1-2,P1-8,P2-8,P3-7,P3-10`), `R6_N15` (1 of 14: `F-09`), `R6_H15` (2 of 24: `P2-2,P3-8`).
- **Live Static Hygiene Verification:** `0` files `> 600` LOC (max: `smoke_3browser_wasm.mjs` = `598`, `FightScreen.tsx` = `594`, `DaoDoScreen.tsx` = `588`); **`1` CRLF file** (`v2/apps/web/src/ui/windows/fight/art_icon_set.ts`, `121` CR bytes -> `RC608-P2-32`); `0` raw `#hex` outside `theme/**`; `0` `as any`/`as unknown as`/`@ts-ignore`; `0` missing static `/assets/...` paths.

---

## 1. `[REGRESSION]` vs `[PRE-EXISTING]` Split (Post-Wave 8 `HEAD` `7e97463e8` Baseline)

| Severity | Total RCs | `[REGRESSION]` | `[PRE-EXISTING]` | Web UI `RC608-*` (`REG / PRE`) | Cross-Crate `XCR-*` (`REG / PRE`) |
|---|---:|---:|---:|---:|---:|
| **P0** | **8** | **6** | **2** | 5 (`3 / 2`) | 3 (`3 / 0`) |
| **P1** | **47** | **39** | **8** | 40 (`33 / 7`) | 7 (`6 / 1`) |
| **P2** | **45** | **19** | **26** | 41 (`18 / 23`) | 4 (`1 / 3`) |
| **P3** | **18** | **3** | **15** | 17 (`3 / 14`) | 1 (`0 / 1`) |
| **Total** | **118** | **67 (56.8%)** | **51 (43.2%)** | **103 (`57 / 46`)** | **15 (`10 / 5`)** |

**Key Regression Driver:** Wave 12 promoted ~20 new non-optional/nullable fields onto `sim-api` DTOs (`AuctionDetailView.player_entered`, `MarketView.{has_shadow_desk,shadow_fence_mult,cargo_weight,cargo_capacity,shadow_lots}`, `DaoSideTreeDto.free_remaining`, `CharacterView.known_manuals`, `FormationBoardView.{offense,defense}_talisman`, `CharacterView/TieRowDto.co_residing`) while `sim-session` view builders shipped placeholder defaults (`false`, `0.0`, `0`, `None`, `Vec::new()`) that shadowed previously working TS `??` fallbacks, plus Wave 12's `bgContentRef.inert` wrapper trapped non-portaled `SettingsModal`, `TooltipLayer`, and `ToastStack`.

---

## 2. Strictly Disjoint Wave 13 Swarm Sub-Lanes (`ZERO` Shared Files)

| Sub-Lane | Exclusive Writable Paths (`v2/apps/web/`) | P0 | P1 | P2 | P3 | Total |
|---|---|---:|---:|---:|---:|---:|
| **`8A`** | `index.html`, `src/{App.tsx,main.tsx,vite-env.d.ts,client/**,l10n/**,theme/**}`, `src/ui/{shell,hud,turn,input,outliner,components,widgets,overlays,settings,tooltip}/**` *(excl. `MapFloatingLabels.tsx`, `MapLensPopover.tsx`, `MapBottomBar.tsx`, `MapContextMenu.tsx` owned by `7A`)* | 2 | 18 | 21 | 10 | **51** |
| **`8B`** | `src/ui/windows/{abode,beasts,character,dao_do,fight,inventory,refining,talismans,tribulation}/**` | 2 | 14 | 11 | 2 | **29** |
| **`8C`** | `src/ui/windows/{auction,barter,character_finder,codex,economy,market,news,provinces,quests,rankings,relationships,sect,succession,wiki,world_legends}/**`, `scripts/smoke_3browser_*.mjs` | 1 | 8 | 9 | 5 | **23** |
| **`XCR`** | Zero Web UI edits — routed to `1A`, `3`, `4`, `5A`, `5B`, `5C`, `6`, `L10n-Batch`, `Art` | 3 | 7 | 4 | 1 | **15** |
| **Total** | **0 overlapping files across `8A` / `8B` / `8C` / `7A` / `7B` / `6` / Rust** | **8** | **47** | **45** | **18** | **118** |

---

## 3. Cross-Worker Swarm Interface Contract Table (Lock Before Wave 13 Edits)

Every cross-worker seam below MUST stay wire-compatible while `8A`/`8B`/`8C` execute in parallel with `1A`, `3`, `4`, `5A`, `5B`, `5C`, `6`, `7A`, `7B`.

| Contract ID | Web Lane | Paired Worker(s) | Exact Wire / DOM / API Contract (Locked Schema & Semantics) |
|---|---|---|---|
| **C-01** | `8A` | `7B` | **Title-Screen Audio Seam (`audio_context.ts:96`):** `const onTitleScreen = shell.onTitleScreen === true \|\| (world.onTitleScreen ?? true);`. `8A` (`shell_nav_effects.ts:88`) sends `onTitleScreen: ids.includes("title_new_game")`; `8A` (`use_shell_media.ts`) owns sole `updateAudioWorldContext({ onTitleScreen: !worldLoaded, ... })` (remove duplicate call in `TopHudBar.tsx:175` and both DOM queries for `overlay-title_new_game`). |
| **C-02** | `8A` | `7A` | **Map Shell & Popover Seam:** (1) `7A` (`map_host.ts`) exposes `setLoopPaused(paused: boolean)` on `MapHostHandle`; `8A` (`App.tsx`) pauses map RAF when `fullScreenState.visible` (non-WebGL opaque routes) or `settings.reduced_motion && !keyPanning`, and moves `setReducedMotion`/`setColorblind`/`setSnapshot` effects AFTER `mountMapHost`. (2) `7A` (`MapLensPopover.tsx`) adds optional `readonly locale?: SupportedUiLocale`; `8A` (`App.tsx:416`) passes `locale={activeLocale}`. (3) `7A` (`map_input.ts`) adds `[data-testid="full-screen-host"]` to `MODAL_BLOCKER_SELECTOR`; `8A` (`ShellWindowHosts.tsx:536`) keys `map_context` by `${entry.id}:${entry.subject}` (and `7A` resets `status`/`busy` on prop change). |
| **C-03** | `8A` | `7A`/`7B` | **Portal & Z-Index Ladder (`theme/rosewood.css`):** Define monotonic CSS vars `--ttd-z-hud-stack: 42` (`> drawer 40`, `< fullscreen 45`), `--ttd-z-toast: 62`, `--ttd-z-places: 66`, `--ttd-z-observer-journal: 68`, `--ttd-z-god-mode: 70`, `--ttd-z-map-context: 71`, `--ttd-z-perk-picker: 75`, `--ttd-z-event-modal: 78`, `--ttd-z-picker: 82`, `--ttd-z-title-new-game: 84`, `--ttd-z-game-menu: 86`, `--ttd-z-settings-modal: 88`, `--ttd-z-tooltip-base: 90`. `8A` portals `SettingsModal`, `TooltipLayer`, and `ToastStack` to `document.body` outside `bgContentRef.inert`. |
| **C-04** | `8A` | `6` | **Electron Transport & Native Save-Slot IPC:** (1) `8A` (`port_protocol_helpers.ts:16-26`) & `6` (`sim-protocol.js:13-23`) BOTH add `"possess_npc"` to `WORLD_REPLACE_COMMANDS` (10 cmds). (2) `8A` (`electron_client.ts`) checks `claimedHandshakePorts.has(nextPort)` unconditionally before `if (!restarted)`, retains unconsumed `handshakeReconnectMeta` until first `setOnReconnect`, and closes/failsAll RPCs inside `onSimCrashed`. (3) `8A` (`game_menu_storage.ts`) treats `window.ttdDesktop.*SaveSlot` as strictly authoritative (never falls through to OPFS/`localStorage` on `null`/error; returns `{ ok, error }` from `deleteOpfsSlot`). (4) `5B` (`save.rs:38-47` `SaveMeta`) adds `#[serde(default)] pub year: i32`, consumed by `6` (`save-slots.ts:167-189`). (5) Optional binary `Uint8Array` save IPC upgrade (`H14-P2-8`): lock additive overload or retain base64 fallback until `6` & `8A` switch together. |
| **C-05** | `8A` | `1A` / `5C` | **`WorldSummaryView`, `ObserverDashboardView`, `SettingsView`, `PendingModalPayload` Extensions (all `#[serde(default)]` + `#[ts(optional = nullable)]` where optional):** (1) `WorldSummaryView`: add `playthrough_status: String`, optional `biome`/`region_name`/`climate_band: Option<String>`, `temp_c: Option<f64>`. (2) `ObserverDashboardView`: add `milestones: Vec<String>`, `sandbox_enabled: bool`, `arcs: Vec<WatchlistEntryDto>`, `memorials: Vec<WatchlistEntryDto>`, and normalize `"npc"` -> `"person"` in `watched`. (3) `SettingsView`: align default audio buses `80/80/80/80/80` (`1A` `settings.rs` + `8A` `shared_session.ts`) and add `retreat_wake_on_event: bool`, `retreat_wake_on_season_cap: bool`, `retreat_max_seasons: u32` (`1..=200`). (4) `PendingModalPayload`: add `WayGlimpse { offers: Vec<DaoGlimpseOfferDto>, way_id: Option<String> }` and `TribulationReward { rewards: Vec<TribulationRewardDto> }` emitted by `5C` (`views/lifecycle.rs:679`). |
| **C-06** | `8B` | `7B` | **Fight Flash Safety, SFX Budget & Dao Do Hotkey Seam:** (1) `7B` (`vfx_timeline.ts`, `palette.ts`, `fight_scene.ts`) adds optional `playbackSpeed?: number` to `EvalFrameOptions` and `FightScene.setPlaybackSpeed(effectiveSpeed)`; `8B` (`FightScreen.tsx:385-390,456`) passes `playbackSpeed: playing ? speed * paceMult : 1`. (2) `8B` (`FightScreen.tsx:118,136`) passes `preloadStems` directly into `createLiveCombatSfxMixer(h.sfxRecipes, { isTribulation, preloadStems })` and deletes duplicate `loader.preloadMany`. (3) `7B` (`dao_events.ts:214-224`) removes `stopImmediatePropagation()` on bare `D` so `8A`/`8B` `D` hotkey toggles Dao Do cleanly. |
| **C-07** | `8B` | `1A` / `5A` / `5C` | **Cultivation/Craft/Combat DTOs & Commands:** (1) `DaoDoView`: add `is_player: bool`; `5C` (`views/dao.rs:404,473`) computes real `free_remaining` via `free_remaining_in(...)` and resolves pending offers from `offers -> offer -> way_id/preferred_ways`. (2) `FormationBoardView`: `5C` (`views/fight.rs:156-157`) hydrates real `offense_talisman`/`defense_talisman`; `5A` (`actions/observer.rs:647-659`) treats both-null `set_fight_prep` as clear-both on `preset_slot`. (3) `AbodeDetailView`: add `is_rented: bool`, `can_leave_abode: bool`; `5C` (`views/craft_abode.rs:253-369`) computes real `price_mult`, `max_level`, `saved_lt`, fixes fallback work IDs; `5A` (`actions/abode_beasts.rs`) implements `"leave_abode"`. (4) `Refining`: `5A` (`actions/refining.rs:140`) threads `args.item_id` into `op_multi_begin`; `5C` (`views/craft_abode_workshop.rs`) normalizes `RefiningRecipeDto.tier` to 1-based (`1..=5`) and adds `TalismanItemDto.{slotted: bool, slot_index: Option<u32>, reserved: bool, consigned: bool, qty: u32}`; `5A` supports `talisman_op: "unslot_talisman"` (or `8B` routes to `craft_action: "slot_talisman", recipe_id: "unslot"` clearing both `slotted_talismans` and `slotted_phu_bao`). (5) `CharacterView`: `5C` (`views/character.rs:236,527`) populates `known_manuals` from `person.techniques` and emits directional `"master"`/`"disciple"` for `su_do`. (6) `ItemCardDto`: add `attuned_way_id: Option<String>` (do NOT add `sealed`, since `"unseal_item"` is retired). (7) `Tribulation`: `5A` (`actions/turn_cult_trib.rs:491`) stores `FightPlaybackView` under `replay_fight_id` in `practice_fights`; `5C` emits `pha_canh_count: u32` (or `TalismanItemDto.{qty,reserved,consigned}`). |
| **C-08** | `8C` | `1A` / `3` / `4` / `5A` / `5C` | **World/Econ/Social DTOs & Commands:** (1) `AuctionDetailView`: `5C` (`views/craft_abode.rs:424-429,580`) emits real `player_entered` and gates `"live"` lot status on entry; `5A` (`actions/economy.rs:497-501`) aligns `matches_live_lot` with `lot_id ?? id ?? "lot_{idx+1}"`. (2) `MarketView` / `MarketPriceDto`: `5C` (`views/world_market.rs:146-184`) computes real `claim_box_count` (scanning `claim:*:<pid>`), `has_shadow_desk`/`shadow_fence_mult`/`shadow_lots` via shared `resolve_black_market_hub` (also called by `5A` `world_misc_auction_helpers.rs:101`), `cargo_weight`/`cargo_capacity` via `market_eval`, plus `MarketPriceDto.{max_buy_qty: u32, base_value_lt: f64}`. (3) `co_residing`: `4` (`service.rs:373-417`), `5A` (`story_life.rs:15-44`), `3` (`tie_tick.rs:418-437`), and `5C` (`views/{character,story}.rs`) synchronize `home_id`, `extras["co_residing"]`, and `extras["co_residing_with"]`. (4) `TieRowDto`: add `#[serde(default)] pub debt_strength: f64` (`0..=100`) and keep `debt_lt` strictly LT currency (`1A`/`5C`). (5) `Sect`: `3` (`members.rs:208-221`) allows branch-hall `join_sect`; `1A`/`5C` (`views/world.rs`) emits `SectWarDto.{is_vassal: bool, sect_key: String}`, `SectView.player_expelled: bool`, and ports `SectEconomy.treasury_stock_for`. (6) `SuccessionDetailView`: `1A`/`5C` (`views/lifecycle.rs:362-381`) adds `playthrough_mode: String` and gates `can_retire_peacefully` on `level >= level_cap && detect_blocker().is_none()`. (7) `Barter`/`Economy`/`WorldLegends`/`Places`/`Quests`/`CharacterFinder`: `5C` populates `BarterDetailView.peers`, `EconomyDetailView.sect_treasuries`, `WorldLegendsView.{wars,relics}`, `PlaceDetailView.residents: Vec<PlaceResidentDto>`, `QuestSummaryDto.total_stages`, `QuestBoardSlotDto.board_id` (`place_id` for personal offers), filters `CharacterFinder.{person_ids,location_filter}` pre-pagination (`host_dispatch.rs:532`), and filters/flags `is_beast`; `5A` returns `err("forbidden")` on unauthorized `op_toggle_gp_access(false)`. (8) `1A` (`command.rs:410-415`): add `#[ts(optional)]` on `BarterCommit.{player_boot_lt,npc_boot_lt}`. |
| **C-09** | `8A`/`8B`/`8C` | `L10n-Batch` / `Art` | **Non-Code Asset & PO Boundaries:** Never hand-edit `assets/l10n/ui/zh_CN.po` (`XCR-P2-01` `history.great_project_completed` routed to Batch API pipeline). `Art` paints `elem_hu_khong_cb.png` & `elem_huyet_cb.png` (`XCR-P2-02`) before `8A` registers them in `ELEM_CB_SET`. |

---

## 4. Verified P0 Root Causes (`8` Total: `5` Web UI `RC608-P0-*` + `3` Cross-Crate `XCR-P0-*`)

### `RC608-P0-01` [`8A`] `[REGRESSION]` — `SettingsModal`, `TooltipLayer`, and `ToastStack` Trapped Inside `inert` Subtree During All 8 Full-Screen Routes
- **Raw Sources (1):** `R6_X04 P0-02` *(primary)*.
- **Locations:** `v2/apps/web/src/ui/shell/ShellWindowHosts.tsx:155-160,287-304`, `v2/apps/web/src/App.tsx:397,457,459,492`, `v2/apps/web/src/ui/settings/SettingsModal.tsx:45,165-177`, `v2/apps/web/src/ui/tooltip/TooltipLayer.tsx:435`, `v2/apps/web/src/ui/hud/ToastStack.tsx:206`.
- **Root Cause:** `ShellWindowHosts.tsx:158` sets `bgContentRef.current.inert = activeFull !== null` on the wrapper around `{children}` (`<main>` in `App.tsx:397`). `SettingsModal`, `HudOverlaysMount` (`ToastStack`, `zIndex: 33`), and `TooltipLayer` render inside `{children}` without `createPortal(..., document.body)`. Per the HTML `inert` spec, an `inert` ancestor blocks pointer events, clicks, and focus on every DOM descendant regardless of `z-index` or `popover="manual"`.
- **Impact:** Pressing `Esc` in `FightScreen` (or clicking `Settings` in `GameMenuOverlay` over any of the 8 full-screen routes) renders `SettingsModal` visually on top (`zIndex: 88`) with every button, slider, dropdown, and Close action completely dead; full-screen command toasts are buried under `FULLSCREEN_STYLE` (`45`) and inert.
- **Concrete Fix Spec:** Portal `SettingsModal`, `TooltipLayer`, and `ToastStack` via `createPortal(..., document.body)` (matching `WindowTooltipPortal` / `GameMenuOverlay`) or render them outside `bgContentRef` in `ShellWindowHosts.tsx`. Raise `ToastStack` to `--ttd-z-toast: 62` (`> 45`, `< 66`).

### `RC608-P0-02` [`8B` + Handoff `1A`/`5C`] `[REGRESSION]` — Direct NPC `Đạo Đồ` Inspection Leaves `playerPersonId === null`, Bypassing `readOnly` and Silently Mutating the Player's Own `Đạo Đồ`
- **Raw Sources (2):** `R6_N19-02` *(primary)*, `R6_H19-25` *(1 dup merged)*.
- **Locations:** `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx:95-182`, `v2/apps/web/src/ui/windows/dao_do/DaoDoSeedsBenchmarkPanel.tsx:128-131`, `v2/apps/web/src/ui/windows/character/route.tsx:300`.
- **Root Cause:** `DaoDoScreen.tsx:164` sets `playerPersonId` ONLY when `subjectPersonId === null`. Navigating from an NPC Character sheet (`character/route.tsx:300`) mounts `DaoDoScreen` directly with `subjectPersonId = "p42"`, leaving `playerPersonId = null` -> `isNpcInspect = false` (`line 130`) -> `readOnly = false` (`line 131`). All backend Dao mutation commands (`actions/dao.rs:40,86,165,264`) call `resolve_person_id(None)` and mutate the **player**. Additionally, `DaoDoSeedsBenchmarkPanel.tsx:128-131` hardcodes `person_id: null` in `fetchDaoSeedPurities`, and `DaoDoScreen.tsx:148-182` omits `locale` from effect deps and fails to reset `activeTab`, `activeWay`, `selectedNodeId`, `plannedRoute`, `masteryPopoverCluster`, `seedsOpen`, `benchOpen`, and `glimpseModalOpen` on `subjectPersonId` switch.
- **Concrete Fix Spec:** (Split `DaoDoScreen.tsx` first — `588` LOC!) Default `readOnly = true` whenever `subjectPersonId !== null` until `daoState.is_player === true` (Contract `C-07`) or confirmed `subjectPersonId === playerPersonId` (always fetch player `person_id` alongside `subjectPersonId` as immediate client defense). Reset all selection/route/way/modal state on `subjectPersonId` change, re-fetch root elements on `locale` change, and pass `subjectPersonId` to `fetchDaoSeedPurities`.

### `RC608-P0-03` [`8A` + Handoff `1A`/`5C`] `[PRE-EXISTING]` — `glimpse_waiting` & `tribulation_reward_waiting` Invisible-Blocker Shell Softlock
- **Raw Sources (1):** `R6_X04 P0-03` *(primary — `8A` shell half; paired with `RC608-P1-19` in `8B`)*.
- **Locations:** `v2/apps/web/src/ui/overlays/hud_overlays_helpers.ts:51-117`, `v2/apps/web/src/ui/overlays/HudOverlaysMount.tsx:266-280`, `v2/apps/web/src/ui/turn/TurnControls.tsx:251`. *(Companion `1A`/`5C`: `PendingModalPayload`, `views/lifecycle.rs:679-686`.)*
- **Root Cause:** `actions/mod.rs:470-498` and `host_commands.rs:432-447` block `AdvanceSeason` and gameplay commands with `glimpse_waiting` / `tribulation_reward_waiting`, yet `build_pending_modal_with_data` (`views/lifecycle.rs:679-686`) returns `has_pending: false, payload: None` because `PendingModalPayload` lacks `WayGlimpse` and `TribulationReward` variants. Closing `DaoDoScreen`/`Tribulation` or loading a save with either blocker leaves `AlertRow`, `TurnControls`, and `HudOverlaysMount` showing zero blocking alert or recovery jump.
- **Concrete Fix Spec:** Consume the new `WayGlimpse` / `TribulationReward` `PendingModalPayload` variants (Contract `C-05`) in `buildHudAlerts` (`hud_overlays_helpers.ts`) to emit high-priority blocking alerts jumping straight to `dao_do` (`"the_way"`) or `tribulation`. As immediate defense-in-depth before Rust lands, inspect `advanceSeason` error codes in `use_world_session.ts` / `TurnControls.tsx`: on `glimpse_waiting` or `tribulation_reward_waiting`, display an actionable alert/toast with a 1-click button opening `dao_do` or `tribulation`.

### `RC608-P0-04` [`8B` + Handoff `7B`] `[PRE-EXISTING]` — Fight Photosensitivity `<= 3 flash/s` Cap Runs in Simulation `tMs` Instead of Wall-Clock Time (6–17 Flashes/Real-s)
- **Raw Sources (1):** `R6_X01-01` *(primary — `8B` half; paired with `7B` `palette.ts`/`vfx_timeline.ts`/`fight_scene.ts`)*.
- **Locations:** `v2/apps/web/src/ui/windows/fight/FightScreen.tsx:385-390,456`, `v2/apps/web/src/ui/windows/fight/PlaybackBar.tsx:236`.
- **Root Cause:** `FightScreen.tsx:385-390` advances `tMs` at `speed * paceMult` (up to `4 * 1.45 = 5.8x`), while `evalFightFrame` (`FightScreen.tsx:456`) calls `clampFlashEvents` over a `1000` **simulation-ms** window (`<= 3` per sim-second = up to 17 flashes per real-second at `4x` + Auto-Pace), violating Blueprint §4.2 and oracle `fight_vfx_layer.gd:484-486` while `PlaybackBar.tsx:236` misleadingly displays `Flash: <=3/3s`.
- **Concrete Fix Spec:** (Split `FightScreen.tsx` first — `594` LOC!) Compute `effectiveSpeed = playing ? speed * currentPaceMult : 1`, pass `fightSceneRef.current?.setPlaybackSpeed(effectiveSpeed)` and `{ reducedMotion, playbackSpeed: effectiveSpeed, ...layout }` into `evalFightFrame` (Contract `C-06`) so both VFX and `PlaybackBar`'s `flashesInWindow` badge enforce `<= 3 flash/real-second`.

### `RC608-P0-05` [`8C` + Handoff `1A`/`5A`/`5C`] `[REGRESSION]` — Black Market Shadow Desk Permanently Hidden & Rejected + Mis-Scoped Hub Check, Fungible Fence Leak & Rounding Drift
- **Raw Sources (5):** `R6_N20-P0-02` *(primary)*, `R6_H20-P0-2`, `R6_X04 P0-05`, `R6_N01-02`, `R6_H20-P1-5` *(4 dups merged)*.
- **Locations:** `v2/apps/web/src/ui/windows/market/route.tsx:188-201,286`, `v2/apps/web/src/ui/windows/market/MarketShadowDeskTab.tsx:91,209,261`. *(Companion `5C`/`5A`: `views/world_market.rs:154-162,181`, `actions/world_misc_auction_helpers.rs:101-112`.)*
- **Root Cause:** (1) `world_market.rs:154-162,181` reads nonexistent `mk_rec.fields["shadow_desk"]` -> `false`, `"shadow_fence_mult"` -> `0.0`, and hardcodes `shadow_lots: []`, defeating `market/route.tsx:188-190`'s `??` fallbacks, while `is_at_black_market` ignores `economy.json` `black_markets.hubs` (`l35`, `l42`, `l1064`). (2) `market/route.tsx:196-200` keys fallback hub detection on `playerLocationId` instead of the viewed `data.market_id`, exposing Shadow Desk on remote regular markets. (3) `MarketShadowDeskTab.tsx:91` admits fungible herbs/ores/materials (rejected by Rust with `fungible_item`), and lines `209,261` use `Math.round` instead of Rust's `Math.floor` (overstating payouts by up to `1 LT`).
- **Concrete Fix Spec:** Pair with Contract `C-08` (`world_market.rs` + `is_at_black_market` using shared `resolve_black_market_hub`). In `market/route.tsx:196-200`, key `hasShadowDesk` strictly on the viewed market (`data.has_shadow_desk` once fixed, never `playerLocationId` when viewing another market) and guard `shadow_fence_mult <= 0`. In `MarketShadowDeskTab.tsx:91,209,261`, filter `eligibleFenceItems` to non-fungible items (plus hot contraband when flagged) and change both payout quotes to `Math.max(1, Math.floor(...))`.

### Cross-Crate-Only P0 Root Causes (`XCR-P0-01` .. `XCR-P0-03` — Zero Web UI Edits)
- **`XCR-P0-01` [`5C`] `[REGRESSION]`** — **Auction House Live Bidding Permanently Soft-Locked (`player_entered: false` hardcoded):** `views/craft_abode.rs:424-429,580-581` unconditionally emits `player_entered: false` (locking all bid/proxy/pass controls in `AuctionLiveStage.tsx:66,188-193`) and prematurely marks lot 0 `"live"` before `auction_enter`. *Raw (4):* `R6_N20-P0-01`, `R6_H20-P0-1`, `R6_X04 P0-01`, `R6_N01-01`.
- **`XCR-P0-02` [`5C`/`5A`/`4`/`3`] `[REGRESSION]`** — **`co_residing` Multi-Seam Rust Desync Permanently Trapping UI on `"Separate"` / `"End Co-Residence"`:** `views/character.rs:197-220` and `views/story.rs:630-642` ignore `extras["co_residing"]`/`extras["co_residing_with"]` and return `true` for any co-located NPC/Đạo Lữ; `service.rs:373-417` never updates `home_id`/`co_residing_with`; `story_life.rs:15-44` leaves `location_id` unchanged on `enable: false`. *Raw (5):* `R6_X04 P0-04`, `R6_N20-P0-04`, `R6_N19-12`, `R6_H19-08`, `R6_N01-04`.
- **`XCR-P0-03` [`5C`] `[REGRESSION]`** — **`DaoSideTreeDto.free_remaining: 0` Hardcoded, Locking Out Free Technique Mastery Allocations:** `views/dao.rs:404-406,473-475` hardcodes `free_remaining: 0, free_available: free_spent` instead of calling `sim_rules::dao::side_tree::free_remaining_in(...)`, causing `SideTreePanel.tsx:359-370` to disable `+ Allocate Rank` whenever shared `budget.unspent === 0`. *Raw (3):* `R6_N19-01`, `R6_H19-11`, `R6_N01-03`.

---

## 5. Verified P1 Root Causes (`47` Total: `40` Web UI `RC608-P1-*` + `7` Cross-Crate `XCR-P1-*`)

### Sub-Lane `8A` (`RC608-P1-01` .. `RC608-P1-18`, `18` P1s)

- **`RC608-P1-01` [`8A` + Handoff `7B`] `[REGRESSION]`** — **Title-Screen Audio Override on Cold Boot / Save-Load Screen & Stale DOM Queries.**
  - *Raw (3):* `R6_N17-P1-01`, `R6_H17-F-01`, `R6_X01-04`.
  - *Loc:* `ui/shell/shell_nav_effects.ts:84-97`, `ui/hud/use_shell_media.ts:188-203`, `ui/hud/TopHudBar.tsx:166-194`. *(Paired `7B`: `audio/audio_context.ts:96`.)*
  - *Fix:* Emit `onTitleScreen: ids.includes("title_new_game") ? true : undefined` in `shell_nav_effects.ts:88` (matching Contract `C-01` OR semantics in `audio_context.ts:96`). Delete both `document.querySelector('[data-testid="overlay-title_new_game"]')` reads and consolidate `onTitleScreen: !worldLoaded` in `use_shell_media.ts`.

- **`RC608-P1-02` [`8A` + Handoff `6`] `[REGRESSION]`** — **Electron `MessagePort` Crash-Recovery Races, Double-Bind, Port Leak, Hanging `onSimCrashed`, & Clobbered Recovery Banner.**
  - *Raw (7):* `R6_N17-P1-02`, `R6_H17-F-02`, `R6_H17-F-14`, `R6_X04 P1-01`, `R6_N14-F4`, `R6_H14-P1-1`, `R6_H14-P1-2`.
  - *Loc:* `client/electron_client.ts:108-127,312-364,398-423`, `ui/hud/use_world_session.ts:199-287`, `ui/shell/shared_session.ts:457-466,524-532`.
  - *Fix:* (1) Retain unconsumed `handshakeReconnectMeta` on `ElectronGameClient.pendingInitialReconnectMeta` and flush on first `setOnReconnect(cb)` (or pass callbacks in `createGameClient`). (2) Hoist `if (claimedHandshakePorts.has(nextPort)) return;` unconditionally BEFORE `if (!restarted)` in `onPortRebind`, add `claimedHandshakePorts.add(nextPort)` on adopt, and close unmatched `restarted: true` ports if no active rebind listener is mounted. (3) In `onSimCrashed` (`electron_client.ts:328-334`), close port, `rpc.failAll("transport_closed", ...)`, `rpc.closeImmediately()`, and set `clientDisposed = true` before notifying UI. (4) Throw a coded Error (`code: loadReply.error.code`) in `shared_session.ts:458,525` and ignore `code === "transport_closed"` and `"simulation utility process restarted"` in `use_world_session.ts:250,282`.

- **`RC608-P1-03` [`8A`] `[REGRESSION]`** — **`isTextInputElement()` Classifies Sliders/Checkboxes/Radios as Text Inputs, Breaking Global Hotkeys.**
  - *Raw (2):* `R6_N17-P1-03`, `R6_H17-F-15`.
  - *Loc:* `ui/input/input_guards.ts:31-47`, `ui/hud/use_shell_hotkeys.ts:154-160,202`.
  - *Fix:* Add `readonly type?: string` to `FocusElementLike`; return `false` for `<input>` types in `{"checkbox","radio","range","button","submit","reset","image","file","color","hidden"}` (matching v1 `input_guards.gd:75-87`). Remove the Escape-only `isNonTextInput` workaround in `use_shell_hotkeys.ts:154-160`.

- **`RC608-P1-04` [`8A`] `[REGRESSION]`** — **`Escape` in `UncontrolledTextInput` Triggers `handleBlur` -> `onCommit` Mutation & Rips Focus Mid-IME.**
  - *Raw (2):* `R6_N17-P1-04`, `R6_H17-F-04`.
  - *Loc:* `ui/input/UncontrolledTextInput.tsx:145-160`, `ui/input/input_guards.ts:110-134`, `ui/outliner/OutlinerPanel.tsx:245-263`.
  - *Fix:* Add `skipNextBlurCommitRef` in `UncontrolledTextInput.tsx` set `true` on `Escape` before `handleEscapeBlurFirst(...)` so `handleBlur` skips `commitValue`; in `input_guards.ts:handleEscapeBlurFirst`, when `isImeComposingEvent(ev)` is `true`, call `onCancelComposition?.()` and return `true` WITHOUT calling `target.blur()` or `ev.preventDefault()` so OS IME cancels preedit cleanly on first `Escape`. Update `OutlinerPanel.tsx:250` to add pins only on `Enter` or `+` click (not blur).

- **`RC608-P1-05` [`8A`] `[REGRESSION]`** — **Five Capture-Phase `Escape` Hijacks & `lensMenuOpen` Short-Circuit Bypass `EscRouter`, Modals, Tooltips, and IME.**
  - *Raw (6):* `R6_N17-P1-05`, `R6_H17-F-06`, `R6_H17-F-08`, `R6_N18-F02`, `R6_H18-P1-13`, `R6_X04 P1-09` *(`8A` half; `8B` DaoDo/Tribulation half in `RC608-P1-29`; `7B` `dao_events.ts` in Contract `C-06`)*.
  - *Loc:* `ui/shell/WindowIconRail.tsx:228-239`, `ui/hud/AlertRow.tsx:124-135,255`, `ui/hud/ObserverHudSuite.tsx:79-90,254-265`, `ui/overlays/TitleNewGameModal.tsx:154-168`, `ui/hud/use_shell_hotkeys.ts:146-152`.
  - *Fix:* Delete early `if (s.lensMenuOpen)` block at `use_shell_hotkeys.ts:148-152`. Remove `{ capture: true }` + unconditional `stopImmediatePropagation()` from all 4 popovers & `TitleNewGameModal`, routing popover dismiss & `!has_active_world` close veto through `EscRouter` below `settingsOpen`/`game_menu`/`event_modal`/tooltips/text-input blur. Reset `AlertRow` `overflowMode` to `null` via effect whenever `popoverAlerts.length === 0`.

- **`RC608-P1-06` [`8A`] `[REGRESSION]`** — **Full-Screen Open Leaves `WindowHost` Drawer Open & Non-`inert`; `F1` Wiki Suspend Leaves `confirmArmed: true` Deadlocking `Escape`.**
  - *Raw (3):* `R6_N17-P1-06`, `R6_H17-F-05`, `R6_H17-F-12`.
  - *Loc:* `ui/shell/ShellWindowHosts.tsx:155-160,202-214,287-313`, `ui/shell/shell_nav_effects.ts:239-256`, `ui/shell/full_screen_host.ts:178-192,296-297`, `ui/hud/use_shell_hotkeys.ts:204,270-272,400-405`.
  - *Fix:* Introduce shared `prepareFullScreenOpen()` closing `WindowHost`, `places_panel`, and `closeAllWindowTooltips()` across all 3 full-screen open paths (matching v1 `map_screen.gd:15125`); make `window-host-drawer` hidden/`inert` whenever `activeFull !== null`. Clear `confirmArmed: false` in `full_screen_host.ts:188` on `suspend_for_wiki` and gate `use_shell_hotkeys.ts:204` with `s.fullScreenState.visible && s.fullScreenState.confirmArmed`.

- **`RC608-P1-07` [`8A`] `[REGRESSION]`** — **`wasm_worker.ts` `handleStep` Discards `error.code` & `domainCode`, Reporting Domain Refusals as Fatal `"sim_fault"`.**
  - *Raw (2):* `R6_N17-P1-07`, `R6_H17-F-13`.
  - *Loc:* `client/wasm_worker.ts:307-321,390-400`.
  - *Fix:* Call `normalizeWasmWireError(value)` whenever `value !== null && (value["kind"] === "error" || value["kind"] === "sim_fault")` on both multi-step and single-step paths (matching Electron `sim-control.js:221-232`).

- **`RC608-P1-08` [`8A`] `[PRE-EXISTING]`** — **First-Win Reverse-EN PO Lookup Shadows `ZH_CORE_GLOSSARY`/`ZH_UI_DICT_*`, Rendering `"Close"` Buttons as `"亲密"` ("Intimate").**
  - *Raw (2):* `R6_N17-P1-08`, `R6_H17-F-03`.
  - *Loc:* `l10n/ui_text.ts:227-236`, `l10n/l10n.ts:459-508`, `ui/overlays/EventDialogueModal.tsx:372`.
  - *Fix:* Check `ZH_CORE_GLOSSARY[norm]` and `ZH_UI_DICT_{A,B}[norm]` BEFORE `translateByEnglish(en, "zh_CN")` in `ui_text.ts:227-236`. In `l10n.ts:ensureReverseEnLookup`, exclude ambiguous English homonyms whose `zh_CN` values conflict across keys (or prioritize `ui.common.*`/`ui.focus.*`/`ui.hud.*` over `ui.dyn.*`). Pass explicit `"关闭"` at `EventDialogueModal.tsx:372`.

- **`RC608-P1-09` [`8A`] `[PRE-EXISTING]`** — **`text_norm.ts` Missing BMP Guard in `composePair` Collides Non-BMP CJK Ext-B Codepoints With ASCII.**
  - *Raw (2):* `R6_N17-P1-09`, `R6_N01-10`.
  - *Loc:* `l10n/text_norm.ts:238-246`.
  - *Fix:* Guard `starter <= 0xffff && m <= 0xffff` before `(starter << 16) | m` to match Rust `sim-core/src/text_norm.rs:289-297`.

- **`RC608-P1-10` [`8A` + Handoff `6`] `[REGRESSION]`** — **`useWorldSession` Cross-Channel Mutation Races & Missing `"possess_npc"` in `WORLD_REPLACE_COMMANDS`.**
  - *Raw (3):* `R6_H17-F-07`, `R6_N17-P2-06`, `R6_N14-F9`.
  - *Loc:* `ui/hud/use_world_session.ts:214-257,349-374,412-545`, `client/port_protocol_helpers.ts:16-26`. *(Paired `6`: `sim-protocol.js:13-23`.)*
  - *Fix:* Add `"possess_npc"` to `WORLD_REPLACE_COMMANDS` (Contract `C-04`). Route `postCommand`, `advanceSeason`, `importY200`, `updateFrontend`, and `patchSettings` through one shared FIFO queue/mutex gated on `reconnectingRef.current`. Add a monotonic `reconnectGenRef` so only the latest reconnect clears `reconnectingRef.current`, and run `resetWorldCaches()` unconditionally when `info?.restarted` is true.

- **`RC608-P1-11` [`8A`] `[REGRESSION]`** — **Tooltip Outside-Click Leak, Missing `onCloseAll` Freeze in `App.tsx`, and Infinite 2.5s Pending-Tooltip Flicker Loop.**
  - *Raw (4):* `R6_N18-F01`, `R6_H18-P1-02`, `R6_H18-P1-01`, `R6_H18-P1-03`.
  - *Loc:* `ui/components/WindowTooltipPortal.tsx:224-235`, `App.tsx:507-544`, `ui/tooltip/TooltipLayer.tsx:305-309,349-358`.
  - *Fix:* (1) In `WindowTooltipPortal.tsx:224-235`, delegate outside `mousedown` to `chain.click(ev.button, pointerHit, false)`; when `true`, call `ev.preventDefault(); ev.stopPropagation();` and install a one-shot capture `click` swallow listener. (2) Pass `onCloseAll={() => { tooltipChainRef.current.closeAll(); bumpTooltip(); }}` in `App.tsx:507-544` and make `onCloseAll` required on `TooltipLayerProps`. (3) In `TooltipLayer.tsx:349-358`, keep showing `"Details unavailable"` or record the dismissed source key (cleared on `mouseLeave`) so auto-dismiss does not loop every 2.5s.

- **`RC608-P1-12` [`8A`] `[REGRESSION]`** — **`window_runtime.ts` `ensureWindowClient({ autoImportWorld: true })` Permanently Returns Disposed `PortGameClient`.**
  - *Raw (2):* `R6_N18-F10`, `R6_H18-P0-02` *(triaged P0 -> P1: `bindSharedSession` clears `bootstrapPromise` in normal shell flow)*.
  - *Loc:* `ui/components/window_runtime.ts:247-276`.
  - *Fix:* Clear `bootstrapPromise = null` in `finally` (and reset `clientInstance = null` when `clientInstance?.isDisposed` is true before checking `bootstrapPromise`).

- **`RC608-P1-13` [`8A` + Handoff `1A`/`5C`] `[REGRESSION]`** — **`ObserverClockBar` `"Run Until..."` Stub, Phantom `ObserverDashboardView` Fields (`milestones`/`sandbox_enabled`/`arcs`/`memorials`), & `"npc"` Watch Filter Drop.**
  - *Raw (7):* `R6_N18-F04`, `R6_H18-P0-01` *(triaged P0 -> P1: user can Pause/Esc)*, `R6_N18-F05`, `R6_N18-F06`, `R6_N18-F07`, `R6_H18-P1-08`, `R6_X04 P2-04`.
  - *Loc:* `ui/overlays/HudOverlaysMount.tsx:292-299,364-398,411-412`, `ui/overlays/ObserverJournalOverlay.tsx:151-155,455-471`, `ui/overlays/hud_overlays_helpers.ts:142,173`. *(Contract `C-05`.)*
  - *Fix:* (1) Track `runUntilState` (`predicate`, `startAbsSeason`, `baselineEra`, `baselineHeadline`) in `HudOverlaysMount.tsx`, pass `runUntilActive={runUntilState !== null}`, stop on predicate match or `>= 40` seasons cap, and clear on manual pause/step/reset. (2) Accept `kind === "person" || kind === "npc"` via shared `isPersonWatchKind` in `ObserverJournalOverlay` and `hud_overlays_helpers.ts`. (3) Consume typed `milestones`, `sandbox_enabled`, `arcs`, `memorials` from `ObserverDashboardView` once Contract `C-05` lands (falling back cleanly to `GodModeState.sandbox_enabled` / `TitleState` for Sandbox Seal if needed).

- **`RC608-P1-14` [`8A`] `[REGRESSION]`** — **`STORY_SEED_LOCALIZED` Matches `0/10` Rust Story Seeds (`8/10` Banner Misses) & 60ms Debounced God Mode Inputs Execute Stale Targets/Bypass Confirm.**
  - *Raw (3):* `R6_N18-F08`, `R6_H18-P1-06`, `R6_H18-P1-04`.
  - *Loc:* `ui/overlays/god_mode_catalog.ts:410-432`, `ui/overlays/GodModeDrawer.tsx:148-152,278-316,490-493`.
  - *Fix:* Replace the 8 drama-arc keys in `STORY_SEED_LOCALIZED` and `resolveStorySeedBanner` with all 10 canonical `seeds.rs` IDs (`anoint_underdog` .. `age_of_cataclysm`) in `en`/`vi`/`zh_CN`. Attach `inputRef` to all 4 God Mode `<UncontrolledTextInput>` fields, read `.current?.value.trim()` synchronously in `executeOp`, and clear `pendingConfirmKey` immediately on `input`.

- **`RC608-P1-15` [`8A` + Handoff `1A`/`5C`/`6`] `[REGRESSION]`** — **Sessionless `Load Save` -> `Resume` Stranding, Phantom `playthrough_status` Ending Guard, Orphan OPFS Overwrite, & Desktop Storage Fallback/Masked Delete Errors.**
  - *Raw (7):* `R6_N18-F09`, `R6_N18-F03`, `R6_H18-P1-07`, `R6_H18-P1-09`, `R6_X04 P2-03`, `R6_N14-F7`, `R6_H14-P1-8`.
  - *Loc:* `ui/overlays/TitleNewGameModal.tsx:219-223`, `ui/overlays/GameMenuOverlay.tsx:285-289,348-381`, `ui/overlays/game_menu_storage.ts:105-128,270-312`. *(Contract `C-04`, `C-05`.)*
  - *Fix:* (1) Keep `title_new_game` mounted under `game_menu` (`z 84 < 86`) when clicking `Load Save` (close `title_new_game` on successful load/import), or disable `Resume` & reopen `title_new_game` when `!hasWorld`. (2) Read typed `worldQuery.data?.playthrough_status === "ended"` (Contract `C-05`). (3) Never let `localSlots` with `byte_len === 0` overwrite server slot metadata (`GameMenuOverlay.tsx:356-359`). (4) In `game_menu_storage.ts`, treat `window.ttdDesktop.*SaveSlot` as strictly authoritative (zero OPFS/`localStorage` fallback on Desktop) and return `{ ok, error }` from `deleteOpfsSlot` so `GameMenuOverlay` surfaces delete failures.

- **`RC608-P1-16` [`8A` + Handoff `1A`/`5C`] `[REGRESSION]`** — **`SettingsModal` Retreat Wake Prefs Unhydrated/Uncapped/Broken Numeric Entry & Slider `draftValues` Snap-Back / Duplicate IPC Patches.**
  - *Raw (5):* `R6_N18-F11`, `R6_N18-F12`, `R6_H18-P1-10`, `R6_H18-P1-11`, `R6_H18-P2-09`.
  - *Loc:* `ui/settings/SettingsModal.tsx:106-109,253-282,302-328,410-468`. *(Contract `C-05`.)*
  - *Fix:* Hydrate Retreat Wake prefs from `SettingsView` on open, set `max={200}` matching `turn_cult.rs:672`, keep string draft state validated on blur/apply instead of `|| 1` mid-keystroke, and reset Retreat Wake prefs in `Reset to Defaults`. Keep slider `draftValues[key]` alive until `settings` reflects the committed value (or `busy` clears) and track dirty/committed keys via `useRef` to eliminate snap-back and `onPointerUp`/`onKeyUp` + `onBlur` double patches.

- **`RC608-P1-17` [`8A`] `[PRE-EXISTING]`** — **`App.tsx` `useEffect` Ordering Drops Initial `setReducedMotion`, `setColorblind`, and `setSnapshot` Before `mountMapHost`.**
  - *Raw (1):* `R6_X01-06`.
  - *Loc:* `App.tsx:99-103,111,143-209`.
  - *Fix:* Move the `mapHostRef.current?.setReducedMotion`/`setColorblind`/`setSnapshot` effects below `mountMapHost` (`App.tsx:210+`) and apply initial values immediately after `mapHostRef.current = handle`.

- **`RC608-P1-18` [`8A`] `[REGRESSION]`** — **`PlacesPanelOverlay` Debounced `places-fund-input` Submits Stale/NaN Amounts & Case-Sensitive `v`/`l`/`place:` Parsing Breaks Direct Opens.**
  - *Raw (2):* `R6_H18-P1-05`, `R6_N18-F20`.
  - *Loc:* `ui/overlays/PlacesPanelOverlay.tsx:100-103,167-171,197,373-375,479-486`.
  - *Fix:* Attach `inputRef` to `places-fund-input`, read `.current?.value.trim()` synchronously in `runProjectAction`, reject non-finite or `<= 0` amounts with `ERROR_NOTICE_STYLE` + `refusal`. Normalize `subject` via `subject.trim().replace(/^place:/i, "").toLowerCase()` on mount & prop sync, replacing `startsWith("l")` with `/^l\d+$/i.test(...)`.

---

### Sub-Lane `8B` (`RC608-P1-19` .. `RC608-P1-32`, `14` P1s)

- **`RC608-P1-19` [`8B` + Handoff `5C`] `[REGRESSION]`** — **`dao_do`: Pending Way Glimpse Breaks Story-Event Glimpses, Leaves `Glimpse` Enabled While Pending, Hides Way Tab, & Leaks `pendingGlimpseLocal`.**
  - *Raw (1):* `R6_N19-03`. *(Paired with `RC608-P0-03` in `8A` & `5C` `views/dao.rs:672-694`.)*
  - *Loc:* `ui/windows/dao_do/WayPanel.tsx:116-140,232-239`, `ui/windows/dao_do/DaoDoScreen.tsx:125,160-210,426-429`.
  - *Fix:* Fall back to `state.pending_glimpse_way_id` in `WayPanel.tsx:116-140` if `glimpse_offers` is empty while `hasPendingGlimpse` is true; disable offer `Glimpse` buttons at `:235` when `hasPendingGlimpse`. Auto-select `"the_way"` tab when `hasPendingGlimpse` on load and sync `setPendingGlimpseLocal(nextPending)` after every non-`way_glimpse` command/reload.

- **`RC608-P1-20` [`8B` + Handoff `5A`/`5C`] `[REGRESSION]`** — **`fight`: Formation Prep Talismans Fail to Clear (`invalid_kind`) & Fail to Hydrate Across Reload/Preset Switch.**
  - *Raw (4):* `R6_N19-04`, `R6_H19-03` *(triaged P0 -> P1)*, `R6_X04 P1-06`, `R6_N01-06`.
  - *Loc:* `ui/windows/fight/FormationBoard.tsx:100-110,161-168,544-551`. *(Contract `C-07`: `views/fight.rs:156-157`, `actions/observer.rs:647-659`.)*
  - *Fix:* Match both `t.item_id === hyd || t.template_id === hyd` during hydration (`:103-109`), and once `5A` enables clearing both slots on `preset_slot` (or by sending single-slot clears `"offense_prep"`/`"defense_prep"`), verify `"Clear Prep Talismans"` succeeds and re-hydrates empty.

- **`RC608-P1-21` [`8B`] `[REGRESSION]`** — **`beasts`: Dormant Colony `"Wake & Deploy"` Button Always Fails With `colony_dormant`.**
  - *Raw (3):* `R6_N19-05`, `R6_H19-02` *(triaged P0 -> P1: mode `<select>` wakes colony)*, `R6_X04 P1-11`.
  - *Loc:* `ui/windows/beasts/InsectsTab.tsx:217-241`.
  - *Fix:* When `isDormant && !col.deployed`, dispatch `onColonyOp("set_colony_mode", col.colony_id, "combat")` instead of `"set_colony_deploy"`.

- **`RC608-P1-22` [`8B`] `[REGRESSION]`** — **`beasts`: `InsectColonyExt` Narrows `realm_index: number | null` to `?: number`, Fabricating `"Qi Refining"` on Null Colonies.**
  - *Raw (2):* `R6_N19-06`, `R6_N01-07` *(`8B` primary; `8C` sibling narrowings fixed in `RC608-P1-37`/`P1-38`/`P2-33`/`P3-15`)*.
  - *Loc:* `ui/windows/beasts/InsectsTab.tsx:24-27,142,193`.
  - *Fix:* Delete `InsectColonyExt` cast (generated `InsectColonyDto` already includes `breed_target` & `realm_index: number | null`) and guard `:193` with `col.realm_index !== null`.

- **`RC608-P1-23` [`8B` + Handoff `1A`/`5A`/`5C`] `[REGRESSION]`** — **`abode`: Rented Residence Misclassified as Cave Abode, Un-Housed Players Cannot Rent, & `Leave Abode` Calls Nonexistent Op.**
  - *Raw (4):* `R6_N19-08`, `R6_H19-05`, `R6_X04 P2-02`, `R6_N01-11`.
  - *Loc:* `ui/windows/abode/AbodeHeaderActions.tsx:56-58,116-247`, `ui/windows/abode/route.tsx:82-83`. *(Contract `C-07`.)*
  - *Fix:* Consume typed `data.is_rented` and `data.can_leave_abode` (removing `AbodeDetailViewExt`); disable `Raise Grade` when `isRented`; render a dedicated `"Rent Residence (G#)"` (`abode_op: take_residence`) button alongside `"Claim Abode"` when `!data.has_abode`; keep `Leave Abode` aligned with `5A`'s `"leave_abode"` handler.

- **`RC608-P1-24` [`8B` + Handoff `5A`] `[REGRESSION]`** — **`refining` / `talismans`: `Multi End` Fails `sealing_job_active`, No Cancel Control in Refining, Selected Talisman Dropped, & Unfiltered Picker.**
  - *Raw (3):* `R6_N19-09`, `R6_H19-04` *(triaged P0 -> P1)*, `R6_X04 P1-10`.
  - *Loc:* `ui/windows/refining/RefiningKilnAndNamedTab.tsx:22,287-340`, `ui/windows/refining/route.tsx:171-172`, `ui/windows/talismans/route.tsx:379-385`. *(Contract `C-07`: `actions/refining.rs:140`.)*
  - *Fix:* Filter `ownedTalismans` in `refining/route.tsx:171` to unreserved, unconsigned, non-Phù Bảo combat talismans; add a matching talisman selector in `talismans/route.tsx:369-385` passing `item_id`; route cancelling an active `seal_phu_bao` job in `RefiningKilnAndNamedTab.tsx` to `talisman_op: "cancel_sealing_job"` instead of `refining_op: "multi_end"`.

- **`RC608-P1-25` [`8B` + Handoff `1A`/`5A`/`5C`] `[REGRESSION]`** — **`talismans`: Unslotting Combat Talismans Impossible (Phantom Slot Fields + Nonexistent `unslot_talisman` + Guard Overwrites Slot `"0"`).**
  - *Raw (3):* `R6_N19-10`, `R6_H19-06`, `R6_X04 P1-04`.
  - *Loc:* `ui/windows/talismans/TalismanArsenalTab.tsx:31-38,243-258,319-367`. *(Contract `C-07`.)*
  - *Fix:* Consume typed `slotted`, `slot_index`, and `reserved` from `TalismanItemDto` (passing real `slot_index` to `set_talisman_guard` so slot `"0"` is not clobbered), and align `btn-unslot-talisman-*` with Contract `C-07` (`craft_action: "slot_talisman", recipe_id: "unslot"` or `5A` `talisman_op: "unslot_talisman"`).

- **`RC608-P1-26` [`8B` + Handoff `5C`] `[REGRESSION]`** — **`character`: Unlearned Manual Scrolls Fed Into `set_cong_phap_slot` (`unknown_technique`) & Unconditional `"second"`/`"aux:0"` Slots.**
  - *Raw (3):* `R6_N19-11`, `R6_H19-09`, `R6_X04 P1-05`.
  - *Loc:* `ui/windows/character/CharacterCongPhapEditor.tsx:46-95`. *(Contract `C-07`: `views/character.rs:236` populates `known_manuals`.)*
  - *Fix:* Remove the unlearned inventory-scroll fallback at `CharacterCongPhapEditor.tsx:73-81`, consume `data.known_manuals`, filter options by slot kind (`main` vs `aux`) and root usability, and only render `"second"` / `"aux:*"` slots actually unlocked for the character.

- **`RC608-P1-27` [`8B` + Handoff `1A`/`5C`] `[REGRESSION]`** — **`inventory`: Bound `dao_slip` Fails `way_mismatch` (Sends Arbitrary Way #0) & `dao_an` Displays Broken Picker for Retired Mechanic.**
  - *Raw (3):* `R6_N19-13`, `R6_H19-10`, `R6_X04 P1-07` *(X04's `sealed: bool` fix rejected — `turn_cult_treasures.rs:58-65` retired `"unseal_item"`)*.
  - *Loc:* `ui/windows/inventory/InventoryDetailPane.tsx:100-115,224-258`, `ui/windows/inventory/inventory_helpers.ts:154-156,183-186`. *(Contract `C-07`.)*
  - *Fix:* Consume `item.attuned_way_id` on `dao_slip` (showing bound Way read-only and passing `target_id: null`; only show the 301-Way selector when unattuned). Remove dead `sealed_item` picker for retired `dao_an` and display a clean retired-relic notice.

- **`RC608-P1-28` [`8B`] `[REGRESSION]`** — **`fight`: `FightScreen` Double-Preloads Combat SFX Without `preloadStems`, Blowing `6 MiB` `SFX_CACHE_MAX_BYTES`.**
  - *Raw (1):* `R6_X01-05`.
  - *Loc:* `ui/windows/fight/FightScreen.tsx:118,136`. *(Contract `C-06`.)*
  - *Fix:* Compute `preloadStems = collectFightPreloadStems(pb, h.sfxRecipes, { isTribulation: isTrib })` inside `ensureMixerForPlayback`, pass it to `createLiveCombatSfxMixer(..., { isTribulation: isTrib, preloadStems })`, and delete the duplicate `loader.preloadMany(...)` call at `:136`.

- **`RC608-P1-29` [`8B`] `[PRE-EXISTING]`** — **`fight` & `dao_do` 100% Hardcoded English + `AutopsyPanel` Raw `<BreakdownTable>` Keys + `8B` Capture-Phase `Escape` Traps.**
  - *Raw (2):* `R6_X04 P1-14`, `R6_H19-26` *(+ `8B` half of `R6_X04 P1-09` cross-referenced without double-count)*.
  - *Loc:* `ui/windows/fight/{FightScreen,FormationBoard,AutopsyPanel,FightLogDrawer,PlaybackBar,FightVitalsHeader,FightBottomTrays,fight_dashboard_data}.*`, `ui/windows/dao_do/{DaoDoToolbar,WayPanel,SideTreePanel,MasteryPopover,WayGlimpseModal,DaoDoScreen,DaoDoSeedsBenchmarkPanel}.*`, `ui/windows/tribulation/TribulationPrepControls.tsx:96-105`.
  - *Fix:* (1) Pass `l10n={getWindowL10n()}` to both `<BreakdownTable>` calls at `AutopsyPanel.tsx:199,214`. (2) Localize all user-facing strings across `fight/*` and `dao_do/*` via `useWindowLocale()` + `uiText`/`trUiText` (splitting `FightScreen.tsx`, `DaoDoScreen.tsx`, `FormationBoard.tsx`, `fight_dashboard_data.ts` first!). (3) Guard all 5 `8B` `Escape` listeners (`WayGlimpseModal:79`, `MasteryPopover:44`, `DaoDoToolbar:132`, `DaoDoScreen:185`, `TribulationPrepControls:96`) with `!isImeComposingEvent(ev)`, `!isTextInputActive(ev)`, and no higher-z modal/tooltip open (remove capture-phase `stopImmediatePropagation`).

- **`RC608-P1-30` [`8B`] `[REGRESSION]`** — **`dao_do`: `runLiveDaoBenchmark` Misclassifies `win_code === "flight"` as Loss & Skips `notifySharedRevision()`.**
  - *Raw (1):* `R6_H19-12`.
  - *Loc:* `ui/windows/dao_do/DaoDoSeedsBenchmarkPanel.tsx:204-207`.
  - *Fix:* Classify `w === "flight"` explicitly (not unconditional loss) and call `notifySharedRevision()` when benchmark completes.

- **`RC608-P1-31` [`8B` + Handoff `5C`] `[PRE-EXISTING]`** — **`beasts`: Locked Eggs/Broods Unfiltered & `feed_item_ids` Leaks Non-Core Items Past Index 500.**
  - *Raw (1):* `R6_H19-15`.
  - *Loc:* `ui/windows/beasts/route.tsx:61,89-96`. *(Paired `5C`: `views/craft_abode.rs:684-708`.)*
  - *Fix:* Exclude `it.bound || it.reserved || it.consigned` from `eggItems` and `broodItems` in `beasts/route.tsx:89-90`; change line 94 default from `return true` to `return false` (once `5C` removes the non-core `others` fallback).

- **`RC608-P1-32` [`8B` + Handoff `1A`/`5C`] `[REGRESSION]`** — **`tribulation`: `phaCanhCount` Sums `charges` Across All/Locked/Phù Bảo Talismans Instead of Stack `qty`, & Checkbox Enabled on Bare Attempts.**
  - *Raw (2):* `R6_N19-19`, `R6_H19-16`.
  - *Loc:* `ui/windows/tribulation/route.tsx:194-214`, `ui/windows/tribulation/TribulationPrepControls.tsx:216`. *(Contract `C-07`.)*
  - *Fix:* Consume authoritative `pha_canh_count` (or sum `t.qty` filtered strictly by `!t.is_phu_bao && !t.reserved && !t.consigned && template_id === "pha_canh"`). Disable `checkbox-tribulation-talisman` when no breakthrough pill is owned/selected (`turn_cult.rs:289` ignores `use_talisman` on bare attempts) with explanatory tooltip.

---

### Sub-Lane `8C` (`RC608-P1-33` .. `RC608-P1-40`, `8` P1s)

- **`RC608-P1-33` [`8C` + Handoff `5C`] `[REGRESSION]`** — **`market`: Cargo Weight/Capacity Hardcoded `0/0 wt` + Fallback Unit-Weight Mismatch (`0.5` vs Rust `1` / `storage=0`).**
  - *Raw (2):* `R6_N20-P0-03` *(triaged P0 -> P1: trades still execute, server enforces real cap)*, `R6_H20-P1-2`.
  - *Loc:* `ui/windows/market/route.tsx:249-250,271`, `ui/windows/market/market_helpers.ts:249-256,429`. *(Contract `C-08`: `views/world_market.rs:176-179`.)*
  - *Fix:* Match `sim-world::economy::market_eval::item_weight_unit` in `market_helpers.ts:249-256,429` (`0` for `storage`/planted items, `1` for all other items; `unitWeight: 1` for bulk listings), and guard `cargoVerified` against `cargo_capacity === 0` fallback until `5C` populates live weights.

- **`RC608-P1-34` [`8C` + Handoff `1A`/`5C`] `[REGRESSION]`** — **`market`: `MarketDetailPane` Stock-vs-Price Unit Mismatch Disables Buyable Stock & Prints `"Need 0 more"` + Skewed Breakdown/Curve Note.**
  - *Raw (2):* `R6_N20-P1-01`, `R6_H20-P1-11`.
  - *Loc:* `ui/windows/market/MarketDetailPane.tsx:60-82,167-169,221,248-260`. *(Contract `C-08`: `MarketPriceDto.{max_buy_qty,base_value_lt}`.)*
  - *Fix:* Consume server `max_buy_qty` and `base_value_lt` when present; compute `const outOfStock = estPoolUnits !== null ? estPoolUnits <= 0 : listing.stock <= 0;` and display `"Out of stock / insufficient pool"` whenever `outOfStock` (never `"Need 0 more"` when `deficit <= 0.001`); remove the inaccurate rising Formula G buy-curve note at `:221` (keep curve notes for bulk sells only).

- **`RC608-P1-35` [`8C`] `[PRE-EXISTING]`** — **`market`: Missing Pavilion Pawn (`pawn_item`) Path for Tier-2 Items & Phù Bảo Private Collector Trapped in Shadow Desk.**
  - *Raw (3):* `R6_N20-P1-03`, `R6_H20-P1-6`, `R6_H20-P1-3`.
  - *Loc:* `ui/windows/market/MarketSellTab.tsx:81-86,179-188`, `ui/windows/market/MarketNetworkTabs.tsx`, `ui/windows/market/MarketShadowDeskTab.tsx:92-97`, `ui/windows/market/route.tsx:450-477`.
  - *Fix:* (1) Detect Tier-2 items (`artifact`, `cong_phap`, `manual`, `diagram`, `storage`, `treasure`, or non-stackable `grade >= 2`) in `MarketSellTab` / `MarketPavilionTab` and route them to `dispatchWindowCommand({ kind: "pawn_item", market_id: data.market_id, item_id: it.id })` with `0.55×` appraisal quote. (2) Expose the Phù Bảo Private Collector (`0.60×`, `Math.floor(value_lt * 0.6)`) directly in `MarketSellTab` at all standard markets (matching oracle `market_window.gd:1837` and Rust `world_misc_auction.rs:463`).

- **`RC608-P1-36` [`8C` + Handoff `5A`] `[REGRESSION]`** — **`auction`: Global Claim Box Sends `activeAuctionId` Instead of `null` + `AuctionLiveStage` Unscoped `bidDrafts`, Stale Input After Outbid, & Index Key Remounts.**
  - *Raw (2):* `R6_N20-P1-04`, `R6_N20-P1-05`.
  - *Loc:* `ui/windows/auction/route.tsx:79-85,260-281,413-415`, `ui/windows/auction/AuctionLiveStage.tsx:183-199,245-308`. *(Paired `5A`: `actions/economy.rs:497-501` `matches_live_lot`.)*
  - *Fix:* Pass `auction_id: null` on `btn-auction-claim-box` (`auction/route.tsx:277`). Key `bidDrafts` by `${activeAuctionId}:${lot.lot_id}`, reset `spotlightLotId` on `activeAuctionId` change, clear the lot's draft after successful Bid/Proxy so the input tracks `defaultBid` on NPC counter-bids, and drop `:${idx}` from the `<tr>` key (`AuctionLiveStage.tsx:199`).

- **`RC608-P1-37` [`8C` + Handoff `1A`] `[REGRESSION]`** — **`barter`: Spirit-Stone Boot Permanently Disabled by Stale `BARTER_BOOT_WIRE_SUPPORTED = false` (+ Remove Unsound Nullable Cast).**
  - *Raw (5):* `R6_N20-P1-09`, `R6_H20-P1-4`, `R6_X04 P1-12`, `R6_N01-08`, `R6_H01-P1-4`.
  - *Loc:* `ui/windows/barter/route.tsx:44-58,146-148,358-373,435-441`. *(Contract `C-08`: `command.rs:410-415`.)*
  - *Fix:* Remove `BARTER_BOOT_WIRE_SUPPORTED = false`, enable `#barter-boot-input` capped to `min(maxBoot, floor(player_balance))`, add bidirectional boot toggle/input (`npc_boot_lt`) when `giveSum > takeSum`, and remove `partner_age?: number`/`partner_realm_index?: number` narrowing overrides (`N01-07`) on `ExtendedBarterDetailView`.

- **`RC608-P1-38` [`8C` + Handoff `1A`/`5C`] `[REGRESSION]`** — **`relationships`: `TieCard` Formats Dimensionless Favour (`debt_lt`) as Linh Thạch Currency & Enables Player-Mutating Verbs on Foreign NPCs' Ties.**
  - *Raw (4):* `R6_N20-P1-10`, `R6_N01-09`, `R6_H01-P1-1`, `R6_H20-P1-7`.
  - *Loc:* `ui/windows/relationships/TieCard.tsx:30-36,90-95,127,237-246,280-331`, `ui/windows/relationships/route.tsx:190-205`. *(Contract `C-08`: `TieRowDto.debt_strength`.)*
  - *Fix:* Format `tie.debt_strength` as dimensionless `"Favour"` (`formatNum(..., 1)`) and `tie.debt_lt` strictly as currency once Contract `C-08` splits them (until then, display `tie.debt_lt` as dimensionless favour without `LT` suffix). Pass `isSelfSubject = playerId !== null && data.person_id === playerId` into `TieCard` and hide/disable `Co-Reside`, `Call Help`, `Errand`, and `Adopt Disciple` when inspecting another NPC's ties. Remove `target_age?: number` narrowing override (`N01-07`).

- **`RC608-P1-39` [`8C`] `[PRE-EXISTING]`** — **`character_finder`: Stale-World Freeze on Simultaneous `revision` + `filterKey` Change, Ghost Rows, Unfolded Watched Search, Broken `"Load more"`, & Ignored `subject` Prop.**
  - *Raw (2):* `R6_N20-P1-11`, `R6_H20-P1-8`.
  - *Loc:* `ui/windows/character_finder/route.tsx:54,145-215,473`.
  - *Fix:* Take the soft-refresh branch ONLY when `revChanged && activeFilterRef.current === filterKey && loadedPagesRef.current.size > 0`; prune `rowsRef` keys `>= reply.total` (and empty page tails); replace `.toLowerCase()` with `fold(...)` on `:212`; scan for first unloaded page in `"Load more (+500)"`; wire `useResolvedSubject("character_finder", subject)` into initial search query so `PlacesPanelOverlay` resident clicks filter cleanly.

- **`RC608-P1-40` [`8C` + Handoff `1A`/`5C`] `[REGRESSION]`** — **`succession`: UI Misclassifies `"sandbox"` as Allowing `succeed_life`, `playthrough_mode` Absent on DTO, & `can_retire_peacefully` Omits Level 110 / Blocker Gate.**
  - *Raw (4):* `R6_N20-P1-12`, `R6_H20-P1-10`, `R6_H20-P2-10`, `R6_X04 P2-05`.
  - *Loc:* `ui/windows/succession/SuccessionActionBar.tsx:76-82,173,195,233-248`, `ui/windows/succession/route.tsx:71`. *(Contract `C-08`: `views/lifecycle.rs:362-381`.)*
  - *Fix:* Tighten `modeBlocksContinue` at `SuccessionActionBar.tsx:80` to `playthroughMode !== "continue"` (matching `actions/story_life.rs:174`), consume typed `data.playthrough_mode` once Contract `C-08` lands, and guide sandbox players to **Finalize Sandbox Death** / **Detach to Observer**.

---

### Cross-Crate-Only P1 Root Causes (`XCR-P1-01` .. `XCR-P1-07` — Zero Web UI Edits)
- **`XCR-P1-01` [`5A`/`5C`] `[REGRESSION]`** — Tribulation `"View Strike Playback"` 404s (`actions/turn_cult_trib.rs:491-500` writes fabricated `"trib_{y}_{s}"` without storing `FightPlaybackView` in `practice_fights`). *Raw (1):* `R6_N19-07`.
- **`XCR-P1-02` [`5C`] `[REGRESSION]`** — Abode `views/craft_abode.rs:253-279,303-310,368` hardcodes `price_mult: 1.0`, emits `max_level: 0` on non-formation works, and emits invalid fallback work IDs `"tu_linh_array"` / `"pill_chamber"` (wrong category `"building"`). *Raw (2):* `R6_N19-20`, `R6_H19-13`.
- **`XCR-P1-03` [`5C`] `[REGRESSION]`** — `MarketView.claim_box_count` (`views/world_market.rs:146-154`) ignores place-scoped `claim:<place>:<player>` buckets (always `0`, disabling Market Claim Box buttons). *Raw (2):* `R6_N20-P1-02`, `R6_H20-P1-1`.
- **`XCR-P1-04` [`3`] `[REGRESSION]`** — `sim-world/src/sects/members.rs:208-221` (`join_sect`) rejects all 13 Y200 branch halls (`hall_of` / `sect_hall`) with `wrong_location` despite `sect/route.tsx:136-144` and `actions/sects.rs:38-45` permitting them. *Raw (1):* `R6_N20-P1-06`.
- **`XCR-P1-05` [`1A`/`5C`] `[PRE-EXISTING]`** — `SectView.diplomacy` (`views/world.rs:101-147`) never scans `other.lord_id == Some(sect.id)` or emits `is_vassal`/`"vassal"`, hiding `Demand Tribute` & `Reassure` across all 43 Y200 vassals. *Raw (3):* `R6_N20-P1-07`, `R6_H20-P1-9`, `R6_X04 P1-08`.
- **`XCR-P1-06` [`3`/`5C`] `[REGRESSION]`** — Sect Treasury Shop (`views/world.rs:219-247`) is permanently empty across all 50 Y200 sects (`0` `sect:*` items; missing v1 `SectEconomy.treasury_stock_for` rotating stock). *Raw (1):* `R6_N20-P1-08`.
- **`XCR-P1-07` [`5B`/`6`] `[REGRESSION]`** — Desktop manual save slots lose `year` (`Y0`) on restart because `SaveMeta` (`save.rs:38-47`) omits `year` and `save-slots.ts:16,167-189` discards `meta` & fails regex on manual labels. *Raw (2):* `R6_X04 P1-03`, `R6_N14-F5`.

---

## 6. Verified P2 & P3 Root Causes (Concise Actionable Catalog)

### P2 Root Causes (`45` Total: `8A=21`, `8B=11`, `8C=9`, `XCR=4`)

#### Sub-Lane `8A` P2 (`RC608-P2-01` .. `RC608-P2-21`)
- **`RC608-P2-01` [`8A`] `[REGRESSION]`** (`N17-P2-01`, `H17-F-10`): Delete 11 invisible `opacity: 0; pointer-events: auto` proxy buttons in `WindowIconRail.tsx:337-353`; thread `outlinerOpen` for active highlight (`:278-283`); add `barter`, `beasts`, `refining`, `talismans`, `tribulation`, `succession` to `OBSERVER_Z2_HIDDEN_KINDS` (`:185-192`).
- **`RC608-P2-02` [`8A`] `[PRE-EXISTING]`** (`N17-P2-02`, `H17-F-11`, `H17-F-16`): Extend `focusEl` to `overlay-event_modal`/`overlay-perk_picker` and include `pendingLeaveDecision` in `modalOpen` (`use_shell_hotkeys.ts:161,188-197,230-239`); lift one shared `wikiNavGenRef` across `ShellWindowHosts`/`shell_nav_effects`/`use_shell_hotkeys`; add `hotkeySeqRef` & modal/observer re-checks inside async hotkey `.then()` (`:394-418`).
- **`RC608-P2-03` [`8A`] `[PRE-EXISTING]`** (`N17-P2-03`): Block non-`"auction"` Z6/Places/Wiki navigation in `shell_nav_effects.ts:222` while `fs.visible && fs.active?.kind === "auction"` (`AC-UX-MK-11`).
- **`RC608-P2-04` [`8A`] `[REGRESSION]`** (`N17-P2-04`): Track `ids: readonly string[]` per collapsed duplicate group in `ToastStack.tsx:122-138` and dismiss all IDs together on timeout / `×` click.
- **`RC608-P2-05` [`8A`] `[PRE-EXISTING]`** (`N17-P2-05`, `H17-F-17`): Align `hud_format.ts:184-196` fallback `tu_vi_req` formula with `ladder.rs:117-136` (`m = levels[1] - levels[0]`, `ratio = Math.pow(growth, 1 / (m - 1))`).
- **`RC608-P2-06` [`8A`] `[REGRESSION]`** (`H17-F-09`, `N17-P2-07`, `H17-F-20`): Move `OutlinerPanel.tsx:34` from `right: 104` to `right: 132` (clearing `WindowIconRail`); localize all 7 hardcoded English strings; fix `+` click double-dispatch & clear input; style `+` button with `.ttd-btn-compact` instead of `INPUT_STYLE`.
- **`RC608-P2-07` [`8A`] `[PRE-EXISTING]`** (`N18-F13`, `H18-P2-01`): Raise `HudOverlaysMount.tsx:347` stacking context from `zIndex: 27` to `--ttd-z-hud-stack: 42` and replace all hardcoded overlay/tooltip integer z-indices with monotonic `--ttd-z-*` CSS tokens in `theme/rosewood.css` (Contract `C-03`).
- **`RC608-P2-08` [`8A`] `[REGRESSION]`** (`N18-F14`, `H18-P2-07`): Separate op selection from execution in `GodModeDrawer.tsx:427-432` (add `"Invoke Decree"` button); guard backdrop clicks and close buttons on `busyCmd` in `GodModeDrawer`, `ObserverJournalOverlay`, and `PlacesPanelOverlay`.
- **`RC608-P2-09` [`8A`] `[REGRESSION]`** (`N18-F15`, `H18-P1-12`, `N18-F25`, `H18-P2-10`): Replace passive JSX `onWheel` in `LineageTreeCanvas.tsx:304-308` with native `{ passive: false }` listener; add IME guard, `en_PSEUDO`, shared `centerOnSubject()` on Reset, symmetric pan bounds, and `onFocus`/`onBlur` tooltips on nodes.
- **`RC608-P2-10` [`8A` + Handoff `1A`/`5C`] `[PRE-EXISTING]`** (`N18-F16`, `H18-P2-11`): Consume structured `PlaceDetailView.residents` as `<EntityLink targetKind="character" />` in `PlacesPanelOverlay.tsx:434-456` (fallback navigates with `subject` now consumed by `RC608-P1-39`); surface `province_list` fetch errors with retry (`:133`).
- **`RC608-P2-11` [`8A`] `[PRE-EXISTING]`** (`N18-F17`): Recognize `market:` in `inferWindowKindForEntity` (`window_runtime_helpers.ts:144`) and add `/i` flag to prefix stripping in `EntityLink.tsx:51`.
- **`RC608-P2-12` [`8A`] `[PRE-EXISTING]`** (`N18-F18`, `N18-F21`, `H18-P2-08`): Wire `aria-describedby` between tooltip triggers and open tooltip card IDs (`TooltipLayer.tsx:444-462`, `EntityLink.tsx:57-70`); decouple lock-ring progress from `TooltipChain.version` (`tooltip_chain.ts:152-169`) to eliminate ~20 Hz layout thrashing; add IME guards on `TooltipLayer.tsx:182` and `HistoricalChartCanvas.tsx:460`.
- **`RC608-P2-13` [`8A`] `[REGRESSION]`** (`N18-F19`, `H18-P2-03`, `X01-09`): Gate `perk-payload-pending` strictly on `offers.length > 0` (`PerkPickerOverlay.tsx:225-237`); fix ARIA `radiogroup` + arrow-key + IME guards + unique `data-testid` per card (`PerkPickerOverlay.tsx:247,318`, `EventModalSections.tsx:190`); switch `PerkPickerOverlay.tsx:154` SFX from `"breakthrough"` to `"sfx_daodo_keystone_awaken"`.
- **`RC608-P2-14` [`8A`] `[REGRESSION]`** (`N18-F22`, `H18-P2-13`, `H18-P2-04`, `H18-P2-05`, `N18-F26`): Map `"arcs"` -> `"arc"` in `HudOverlaysMount.tsx:419`; add seq ref to `handleFollowSpotlight` & ref-merged `persistObserverAutoPause`; clear `ObserverJournalOverlay` watch/replay inputs ONLY when `res.ok` (`:316,378`) and share `zh_CN`-capable `classifyHeadline` (`:103-109`).
- **`RC608-P2-15` [`8A`] `[PRE-EXISTING]`** (`N18-F23`, `H18-P2-06`): Export reactive `useDocumentColorblind()` hook for `PerkPickerOverlay`, `TitleNewGameModal`, and `ItemCardView`; clear `CompanionMaterialPicker` search input DOM value on `payload` change (`:121-126,265`).
- **`RC608-P2-16` [`8A`] `[REGRESSION]`** (`H18-P2-02`): Bound `viewCache` in `window_runtime.ts:97` with LRU eviction (`MAX_WINDOW_VIEW_CACHE_ENTRIES = 256`).
- **`RC608-P2-17` [`8A`] `[PRE-EXISTING]`** (`X04-P2-06`): Replace prototype `<title>` in `v2/apps/web/index.html:6` with `Ten Thousand Daos` and sync localized `document.title` in `App.tsx`.
- **`RC608-P2-18` [`8A` + Handoff `1A`/`5C`] `[REGRESSION]`** (`X01-10`, `X04-P3-01`, `H01-P2-2`): Consolidate `updateAudioWorldContext` in `use_shell_media.ts` (remove duplicate in `TopHudBar.tsx:175`); consume real `WorldSummaryView.{biome,region_name,climate_band,temp_c}` once Contract `C-05` lands and remove all dead `Extended*View` phantom casts (`H01-P2-2`).
- **`RC608-P2-19` [`8A` + Handoff `7A`] `[PRE-EXISTING]`** (`X01-11`, `N15-F-09`, `H15-P2-2`): Pause Campaign Map RAF via `MapHostHandle.setLoopPaused` on opaque full-screen routes & `reduced_motion` (`App.tsx:143-265`), pass `locale={activeLocale}` to `<MapLensPopover>` (`App.tsx:416`), and key `map_context` by `${entry.id}:${entry.subject}` (`ShellWindowHosts.tsx:536`) (Contract `C-02`).
- **`RC608-P2-20` [`8A` + Handoff `1A`] `[PRE-EXISTING]`** (`N01-14`, `H18-P2-14`, `X04-P2-08`): Align `DEFAULT_SETTINGS` audio buses in `shared_session.ts:26-30` to `80/80/80/80/80` (with `1A` `settings.rs`); add all missing `zh_CN` entries for the 64+ two-arg `uiText` calls into `zh_ui_dict_{a,b}.ts` + explicit `zh`/`hintZh` on `GOD_TABS` & `PERK_MECHANIC_HINTS`.
- **`RC608-P2-21` [`8A` + Handoff `6`] `[PRE-EXISTING]`** (`H14-P2-8`): Coordinate binary `Uint8Array` save-slot transfer in `game_menu_storage.ts:185-205` with `6` (`ipc-handlers.ts`/`save-slots.ts`) to remove ~4× base64 memory spike on large saves (Contract `C-04`).

#### Sub-Lane `8B` P2 (`RC608-P2-22` .. `RC608-P2-32`)
- **`RC608-P2-22` [`8B`] `[REGRESSION]`** (`N19-14`): OR OS `prefers-reduced-motion: reduce` with `settings.reduced_motion` across `FightScreen.tsx:221` and `{tribulation,abode,refining,talismans}/route.tsx`; persist `FightScreen` `Calm` toggle (`:588`).
- **`RC608-P2-23` [`8B`] `[PRE-EXISTING]`** (`N19-15`, `H19-29`): Gate `AutopsyPanel` `Rematch` on `!props.locked` (`FightScreen.tsx:554`); expand `LAY_MODES` & `GUARD_MODES` in `formation_board_helpers.ts:12,14` to canonical `observer.rs` subsets.
- **`RC608-P2-24` [`8B`] `[PRE-EXISTING]`** (`N19-17`, `H19-19`, `H19-20`): Add `"maintain"` to `COLONY_MODES` (`InsectsTab.tsx:30`); show exact `tam_ma`/`tu_vi` natal penalties and disable Deploy/Feed/Tend/Advance when `!beast.hatched` (`BeastsTab.tsx:225-381`).
- **`RC608-P2-25` [`8B`] `[PRE-EXISTING]`** (`N19-18`, `H19-07`, `H19-17`, `H19-28`): Add `"evade"`/`"conceal"` to `VALID_UTILITY_CONTEXTS` and all 13 Rust guard rules to `GUARD_OPTIONS` (`talisman_helpers.ts:18,21`); gate Phù Bảo toggles on having a slotted Phù Bảo and `multi_continue` on paused job (`talismans/route.tsx:230-346`, `RefiningKilnAndNamedTab.tsx:309-325`); display stack `qty` when emitted.
- **`RC608-P2-26` [`8B` + Handoff `5C`] `[PRE-EXISTING]`** (`N19-21`, `H19-01` *[demoted P0 -> P2: `refining/route.tsx:165` excludes `named_forge`, and `RefiningKilnAndNamedTab.tsx:218` uses 1-based `selectedTier`]*, `H19-27`, `X04-P2-07`): Fix `T0` tier display across `RefiningRecipesTab.tsx:244`, `TalismanDrawCanvas.tsx:264,282`, and `TalismanArsenalTab.tsx:99`; remove dead `Learn` button on non-`named_forge`/alchemy rows (`RefiningRecipesTab.tsx:315-346`); adjust `:303` to 1-based; gate `RefiningItemsTab` ops once eligibility flags land; drop phantom `sealing_job` cast (`refining/route.tsx:172`).
- **`RC608-P2-27` [`8B` + Handoff `5C`] `[PRE-EXISTING]`** (`N19-22`, `H19-21`, `H19-31`): Map `"su_do"` ties to `branch = "su_mon"` in `CharacterTabs.tsx:328-347`; replace `resolveTieIconUrl` (`character_helpers.ts:311-318`) with shared `resolveTieIcon`; key equipped gear cards by `${g.slot}:${g.item_id ?? idx}` (`CharacterTabs.tsx:283`); add `zh`/`hintZh` to `INTERACT_VERBS` (`CharacterInteractTab.tsx:379,386`).
- **`RC608-P2-28` [`8B`] `[PRE-EXISTING]`** (`H19-22`, `H19-23`): Gate `discard_bound` on `item.bound && item.kind.toLowerCase() === "artifact"`, disable `Pawn` on `reserved || consigned`, filter `targeted_purity` elements to owned roots (`InventoryDetailPane.tsx:183-299`); pass server-side `category` filters & paginate `>500`/`>200` inventories across `inventory`/`refining`/`beasts`/`talismans`/`character`/`tribulation`.
- **`RC608-P2-29` [`8B`] `[PRE-EXISTING]`** (`H19-24`): Disable `btn-way-apply-node` in `WayPanel.tsx:305` when `!unlockedSet.has(activeWay.way_id)`.
- **`RC608-P2-30` [`8B`] `[PRE-EXISTING]`** (`H19-14`): Clarify `"Plant Plan Herb:"` label to `"Single-Plot Herb:"` in `AbodePlotsSection.tsx:127` (or wire herb override if supported by backend).
- **`RC608-P2-31` [`8B`] `[PRE-EXISTING]`** (`H19-30`): Display the selected reward's name on the top pending-reward banner button in `tribulation/route.tsx:349`.
- **`RC608-P2-32` [`8B`] `[REGRESSION]`** (`H19-18`, `N19-23`): Convert `v2/apps/web/src/ui/windows/fight/art_icon_set.ts` (121 CRLF lines — sole CRLF file in `v2/apps/web/`) back to strict LF.

#### Sub-Lane `8C` P2 (`RC608-P2-33` .. `RC608-P2-41`)
- **`RC608-P2-33` [`8C` + Handoff `5C`] `[REGRESSION]`** (`N20-P2-02`, `X04-P2-01`, `H20-P3-8`): Route sect-held `rel.holder_id.startsWith("s")` to `"sect"` in `WorldLegendsTabs.tsx:195`, remove `ExtendedLegendPersonDto.age?: number` narrowing (`:56`, `N01-07`), add top-40 sample caveat in `LegendsImmortalsTab` (`:219`); guard `presetLeversBySect` cache in `sect/route.tsx:127-132` & `canAdoptDisciple` checks in `TieCard.tsx:149-154`. *(Paired `5C`: `observer_god.rs:312-313` populate `wars`/`relics`.)*
- **`RC608-P2-34` [`8C`] `[PRE-EXISTING]`** (`N20-P2-03`): Change `const tier = grade >= 3 ? 3 : ...` to `Math.max(1, Math.trunc(grade) || 1)` in `market_helpers.ts:238` so Y200 tiers 4–6 (`talisman4`, `pill4..5`, `artifact4..6`) remain reachable.
- **`RC608-P2-35` [`8C`] `[PRE-EXISTING]`** (`N20-P2-05`, `H20-P3-7`): Normalize `^dao_do/node_(\d+)$` -> `dao_node/$1` in `wiki_helpers.ts:111-130`/`wiki/route.tsx:161`; add `"recipe"`, `"talisman"`, `"treasure"`, `"artifact_base"` to `"item"` in `resolveDeepLinkCategory`; scope `grandTotalCache` (`wiki/route.tsx:46`) to session revision/world epoch.
- **`RC608-P2-36` [`8C` + Handoff `5A`] `[REGRESSION]`** (`N20-P2-06`, `H20-P2-8`, `H20-P2-7`): Remove silent `Math.min(effectiveAmt, 50)` clamp on Great Project Repair (`ProvinceWorksTab.tsx:167,246`); clear `armedVerb` on province switch & defer `province_detail` until `homeProvinceId` resolves instead of flashing `"v1"` (`provinces/route.tsx:100,217-249`). *(Paired `5A`: `world_misc_travel.rs:321-345` return `forbidden` on unauthorized `op_toggle_gp_access(false)`.)*
- **`RC608-P2-37` [`8C` + Handoff `5C`] `[REGRESSION]`** (`N20-P2-07`, `H20-P2-4`, `H20-P2-5`, `X04-P3-02`): Hide/disable `"Visit Board"` in `QuestCards.tsx:354-366` when `board_id` does not match `s*`/`l*`/`v*` (paired `5C` `views/story.rs:255` emitting `place_id`); use global composite `busyKey` in `quests/route.tsx:130-143,396`; render `<RichMarkupText markup={quest.objective} />` (`QuestCards.tsx:172`); consume typed `PlaceDetailView.residents` & `QuestSummaryDto.total_stages` (Contract `C-08`).
- **`RC608-P2-38` [`8C`] `[REGRESSION]`** (`N20-P2-08`, `H20-P2-9`): Fix Y200 living-count check in `smoke_3browser_helpers.mjs:323` (`parsed?.db?.tables?.people ?? parsed?.people` and fail loudly if null); add `glimpse_waiting` & `tribulation_reward_waiting` arms to `buildBlockerResolution` (`:238-259`); add `page.on("requestfailed", ...)` in `smoke_3browser_wasm.mjs:333` *(split file first — `598` LOC!)*.
- **`RC608-P2-39` [`8C`] `[REGRESSION]`** (`H20-P2-1`): Include `revision` from `useSimSession()` in `>500`-item pagination `useEffect` deps in `auction/route.tsx:161`, `market/route.tsx:186`, and `succession/use_succession_inventory.ts:60`.
- **`RC608-P2-40` [`8C` + Handoff `1A`/`5C`] `[REGRESSION]`** (`H20-P2-2`, `H20-P2-3`): Filter Thiên Xu Tông by `rel.sect_key !== "thien_xu" && rel.sect_id !== "s1"` (`SectActionDialogs.tsx:108-113`); gate `Challenge Head`, `Claim Succession`, and `Atone Expulsion` using Elder rank / realm / standing / `player_expelled` (Contract `C-08`).
- **`RC608-P2-41` [`8C`] `[REGRESSION]`** (`H20-P2-6`): Render loading & error notices before empty-state text in `EconomyAuctionsTab` (`EconomySubTabs.tsx:328-345`).

#### Cross-Crate-Only P2 (`XCR-P2-01` .. `XCR-P2-04`)
- **`XCR-P2-01` [`L10n-Batch`] `[PRE-EXISTING]`** (`H17-F-18`): `assets/l10n/ui/zh_CN.po:10594` `history.great_project_completed` has extra `{stage}/{max_stages}` tokens vs `en.po:10877` (fix via Batch API pipeline, never hand-edit).
- **`XCR-P2-02` [`Art`] `[PRE-EXISTING]`** (`H18-P2-12`): Missing `elem_hu_khong_cb.png` and `elem_huyet_cb.png` in `assets/icons/symbols/` (register in `ELEM_CB_SET` once painted).
- **`XCR-P2-03` [`5A`/`5C`] `[PRE-EXISTING]`** (`N19-16`): Fresh character `views/fight.rs:101-111` synthesizes starter diagram while `actions/observer.rs:407-412` rejects `place_diagram_art` with `no_diagram`.
- **`XCR-P2-04` [`5C`] `[REGRESSION]`** (`N20-P2-01`, `N20-P2-04`, `N01-13`): Populate Wave 12 stubbed `Vec::new()` collections in `views/craft_abode_extra.rs:126,204` (`EconomyDetailView.sect_treasuries` & `BarterDetailView.peers`).

---

### P3 Root Causes (`18` Total: `8A=10`, `8B=2`, `8C=5`, `XCR=1`)

- **`RC608-P3-01` [`8A`] `[PRE-EXISTING]`** (`N17-P3-01`, `H17-F-22`): Fix `zh_ui_dict_b.ts:351` `"world supply (m)": "总供给 (M)"`, prune 35 dead dev-note keys, and re-sort 42 A–M keys from part B to part A.
- **`RC608-P3-02` [`8A`] `[PRE-EXISTING]`** (`N17-P3-02`, `H17-F-23`): Enforce `hasMsgidPlural`, `idx <= 16`, and duplicate-index rejection in `po_parser.ts:424-440`; align `l10n.t()` with `tExact()` on plural-only entries (`l10n.ts:376-415`).
- **`RC608-P3-03` [`8A`] `[PRE-EXISTING]`** (`N17-P3-03`, `H17-F-21`, `H17-F-19`): Apply `pseudoTransform` across all `TurnControls.tsx` labels, sync `"End Turn"` fallback to `"Kết thúc mùa"` / `"结束本季"`, consume/drop unused `_l10n` in `TopHudBar.tsx:147`, and expose consistent `resolvedLocale` on `.po` load failure in `use_shell_media.ts:177`.
- **`RC608-P3-04` [`8A`] `[PRE-EXISTING]`** (`N17-P3-04`, `H14-P3-10`, `H17-F-27`): Port `"locale"`-first prefix & `>16 KiB` tail scan into `wasm_worker_helpers.ts`; tighten `isWireResponse()` in `port_protocol.ts:160-175`; drop redundant `reply.revision !== revision` cache write in `use_view.ts:291` and fail closed on `origin === "null"` in `electron_client.ts:77`.
- **`RC608-P3-05` [`8A`] `[PRE-EXISTING]`** (`H17-F-24`, `H17-F-25`, `H17-F-26`): Re-merge `pendingFrontendRef` deltas against latest `summaryFrontendRef.current` on drain (`use_world_session.ts:416`); drop unused `_label` & scans in `buildStructuredPin`/`App.tsx`; import `numericProvId` and add keyboard-accessible selection in `ProvinceLedgerPanel.tsx:55,161`.
- **`RC608-P3-06` [`8A`] `[PRE-EXISTING]`** (`H17-F-28`): Honor `computePanelDrawerWidthPx` floor (`ShellWindowHosts.tsx:277`), place `hud-error` inside top stack (`App.tsx:426`), and default `SeasonPauseBanner` to `"recap"` when `events.length === 0 && hasRecap` (`:199-204`).
- **`RC608-P3-07` [`8A`] `[PRE-EXISTING]`** (`N18-F24`, `H18-P3-01`): Clamp `hoverIdx` on dataset shrink, preserve 1–2 decimals on sub-integer Y-ticks (`span < 10`), scan min/max `years`, and remove named CSS color fallbacks (`HistoricalChartCanvas.tsx`, `historical_chart_helpers.ts`).
- **`RC608-P3-08` [`8A`] `[REGRESSION]`** (`N18-F27`, `H14-P3-7`, `H18-P3-02`, `H18-P3-03`, `H18-P3-04`, `H18-P3-08`): Compute compressed `.ttd2` byte length from `ttd2_base64` for `meta.byte_len` (`GameMenuOverlay.tsx:161`), strip `"(Vietnamese safe)"` placeholder jargon (`GameMenuOverlay.tsx:436`, `CompanionMaterialPicker.tsx:268`), add `Q / F2` to `HOTKEY_ROWS`, separate `Return to Title` from `Quit`, and reuse `partialSettingsPatch` + warn on error in `GameMenuAudioStrip.tsx`.
- **`RC608-P3-09` [`8A`] `[REGRESSION]`** (`H18-P3-05`, `H18-P3-06`, `H18-P3-07`): Gate `PerkPickerOverlay` empty state on `query.error === null`, gate `EventDialogueModal` loading notice on `activePayload.kind === "none"` (and use opponent age/realm when emitted), and distinguish 0-place provinces in `PlacesPanelOverlay.tsx:374`.
- **`RC608-P3-10` [`8A`] `[PRE-EXISTING]`** (`H18-P3-09`): Deferred v1 oracle parity backlog (`TooltipLayer` width/`avoid_rects`/`aria-live`/`_return_focus`, `SettingsModal` extra toggles, `PlacesPanelOverlay` filters/teleport/clues, `GodModeDrawer` 6 tabs/preview/6-dial, `CompanionMaterialPicker` extra pills, `HudOverlaysMount.tsx:239` `reply.fight_id || replayId`, `HistoricalChartCanvas` 5 modes).
- **`RC608-P3-11` [`8B` + Handoff `5C`] `[PRE-EXISTING]`** (`H19-33`, `H19-35`): Surface warning/retry if `items_recipes.json` fails in `abode/route.tsx:87-104`; localize empty plot label when `plot.herb_id === null` in `AbodePlotsSection.tsx` (and stop hardcoding `"Empty Plot"` in `craft_abode.rs:177`).
- **`RC608-P3-12` [`8B`] `[PRE-EXISTING]`** (`H19-34`): Remove `Math.max(8, ...)` zero-value bar floors in `abode/route.tsx:157`, `InsectsTab.tsx:143`, and `TalismanDrawCanvas.tsx:297`.
- **`RC608-P3-13` [`8C`] `[REGRESSION]`** (`H20-P3-1`, `H20-P3-2`): Omit/clamp player `<rect>` at `playerSharePct === 0` (`economy/route.tsx:231-237`); forward `good.id` when clicking trade goods in `EconomySubTabs.tsx:111`.
- **`RC608-P3-14` [`8C`] `[PRE-EXISTING]`** (`H20-P3-3`): Replace `" [unlocked]"` suffix sniffing in `CodexTabs.tsx:59-64` so 100%-complete bare lists cannot invert to `0 / N`.
- **`RC608-P3-15` [`8C`] `[PRE-EXISTING]`** (`H20-P3-4`): Render `±0` when `prev_rating !== null && delta === 0` and localized matches otherwise (`rankings/route.tsx:236`); drop unsound `ExtendedRankingRowDto.age?: number` (`:48`, ref `N01-07`).
- **`RC608-P3-16` [`8C`] `[PRE-EXISTING]`** (`H20-P3-5`): Format `fire_season` as `Y# Season` (`MarketNetworkTabs.tsx:289`), switch `:104` to `resolveItemIcon`, and remove double `fold(folded)` at `market/route.tsx:407`.
- **`RC608-P3-17` [`8C`] `[PRE-EXISTING]`** (`H20-P3-6`): Remove dead `matchesNewsSubCategory` (`news_helpers.ts:46`), use `var(--ttd-text-xs)` (`news/route.tsx:283`), and collapse duplicate `playGameSfx` branches (`auction/route.tsx:174-175`).
- **`XCR-P3-01` [`1A`/`5C`] `[PRE-EXISTING]`** (`N20-P3-01`): Filter `!p.is_beast` by default (or add `is_beast: bool` + opt-in toggle) in `views/observer_god.rs:34-61` `build_character_finder`.

---

## 7. Rejected False Positives (`3`) & Verified Severity Demotions

### Rejected False Positives (`FALSE_POSITIVES = 3`)
1. **`FP-01` — `R6_H18 P1-14`** (`PlaceholderArt.tsx` + `PlayerPortraitDock.tsx:138` proposing replacement with `win_character.png` and deleting `PlaceholderArt`): **REJECTED.** Directly violates user standing rule `placeholder-for-missing-art.md` (2026-11-24), which explicitly mandates magenta-striped `PlaceholderArt` (`PLACEHOLDER`) for missing portraits/art rather than finished-looking stand-ins. Contains `0` raw `#hex`.
2. **`FP-02` — `R6_H15 P3-8`** (`App.tsx:404` omitting `analyticalLens` on `<MapFloatingLabels>`): **REJECTED.** `MapFloatingLabels.tsx:14,85` declares `analyticalLens?: boolean` as an optional override; `label.analytical` is already stamped per label by `map_labels.ts` (`placeGreatSect`). Zero behavioral bug.
3. **`FP-03` — `R6_H19-32`** (`DaoDoScreen.tsx:186` asking to remove `ev.keyCode === 229`): **REJECTED.** On Windows Chromium/Electron Unikey/EVKey/CJK IME, `keyCode === 229` is explicitly required by `input_guards.ts:4-6,55` (`isImeComposingEvent`). Removing it regresses IME protection; replace with `isImeComposingEvent(ev)` inside `RC608-P1-29`.

### Verified Severity Demotions (Merged Into Exact True Severities Above)
- **`R6_H19-01` (`P0 -> P2`, merged into `RC608-P2-26`):** Live-code check of `refining/route.tsx:165` (`!isNamedForge`) proves `named_forge` rows NEVER enter `RefiningRecipesTab.tsx`; live named forging uses `RefiningKilnAndNamedTab.tsx:218` with 1-based `selectedTier` (`1..=5`). Only the `T0` label and dead `:303` branch remain (P2).
- **`R6_H18-P0-01` (`P0 -> P1`, merged into `RC608-P1-13`):** `ObserverClockBar` `"Run Until..."` runs continuously when picked, but Pause / `Esc` immediately stops it (no crash, data loss, or unrecoverable softlock).
- **`R6_H18-P0-02` (`P0 -> P1`, merged into `RC608-P1-12`):** `bindSharedSession` clears `bootstrapPromise = null` (`window_runtime.ts:110`) during normal app lifecycle; only non-shell/standalone disposal triggers the stale promise.
- **`R6_H19-02` (`P0 -> P1`, merged into `RC608-P1-21`), `R6_H19-03` (`P0 -> P1`, merged into `RC608-P1-20`), `R6_H19-04` (`P0 -> P1`, merged into `RC608-P1-24`), `R6_N20-P0-03` (`P0 -> P1`, merged into `RC608-P1-33`), `R6_H19-14` (`P1 -> P2`, merged into `RC608-P2-30`):** Each is a real, high-priority functional defect with an intact core loop / workaround or non-softlocking display bug rather than a P0 deadlock/corruption/safety breach.

---

## 8. Mandatory Regression Test Spec (All `8` P0s + All `47` P1s = `55/55`)

Every P0 and P1 root cause MUST land with its deterministic automated regression test before Wave 13 closes.

### P0 Regression Tests (`8/8`)

| RC ID | Lane | Test File (New or Extended) | Deterministic Setup & Assertion |
|---|---|---|---|
| `RC608-P0-01` | `8A` | `v2/apps/web/tests/wave13_shell_portals.test.ts` | Mount `ShellWindowHosts` with `activeFull = { kind: "fight" }`, open `SettingsModal`, `TooltipLayer`, and `ToastStack`. Assert none has an `inert` ancestor (`el.closest("[inert]") === null`), `SettingsModal` Close button receives click, and `ToastStack` z-index `> 45`. |
| `RC608-P0-02` | `8B` | `v2/apps/web/tests/wave13_daodo_readonly.test.ts` | Mount `DaoDoScreen` directly with `subject="p42"` (no prior player mount). Assert `readOnly === true`, all Allocate/Unallocate/Glimpse/Mastery/SideTree buttons are disabled, zero mutation commands dispatch, and switching `subject` clears `activeWay`/`selectedNodeId`/`plannedRoute`. |
| `RC608-P0-03` | `8A`+`1A`/`5C` | `v2/apps/web/tests/wave13_pending_blockers.test.ts` (+ `sim-session` unit test) | With `pending_way_glimpse` and `pending_tribulation_reward` set, assert `ViewReq::PendingModal` returns `WayGlimpse` / `TribulationReward`, `buildHudAlerts` emits a `severity: "blocking"` alert, and clicking it navigates to `dao_do` (`"the_way"`) or `tribulation`. |
| `RC608-P0-04` | `8B`+`7B` | `v2/apps/web/tests/wave13_fight_flash_cap.test.ts` | Feed synthetic high-hit-density playback at `4x` + `autoPace = true` (`effectiveSpeed = 5.8`). Step real wall-clock `dt = 16.67ms` over 2 real seconds; assert admitted flashes in any rolling `1000ms` real-time window `<= 3` and `PlaybackBar` `flashesInWindow <= 3`. |
| `RC608-P0-05` | `8C`+`5A`/`5C` | `v2/apps/web/tests/wave13_market_shadow.test.ts` (+ `sim-session` unit test) | At Y200 hubs `l35`/`l42`/`l1064`, assert `MarketView.has_shadow_desk === true`, `shadow_fence_mult > 0`, `shadow_lots.length >= 0`, `fence_shadow_item` succeeds; standing at `l42` while remotely viewing `mk:s1` hides Shadow tab; fungible herbs excluded from fence list; quotes match `Math.floor`. |
| `XCR-P0-01` | `5C` | `v2/crates/sim-session/tests/wave13_auction_entry.rs` | On open Y200 auction: assert `player_entered == false` & lot 0 `status != "live"` before entry; after `AuctionEnter`, assert `player_entered == true` & lot 0 `status == "live"`; after `AuctionLeave`, assert `player_entered == false`. |
| `XCR-P0-02` | `5C`/`5A`/`4`/`3` | `v2/crates/sim-session/tests/wave13_coreside_roundtrip.rs` | With colocated Đạo Lữ before co-residing: assert `CharacterView.co_residing == false` & `TieRowDto.co_residing == false`; after `CoResideDaoLu { enable: true }`, assert both `true` + matching `home_id`/`co_residing_with`; after `{ enable: false }`, assert both `false` even while still at same `location_id`. |
| `XCR-P0-03` | `5C` | `v2/crates/sim-session/tests/wave13_dao_free_mastery.rs` | Character with slotted Công Pháp granting free mastery ranks and `tree_points == 0`: assert `DaoDoView.side_trees[i].free_remaining == free_remaining_in(...) > 0` and `free_available >= free_remaining`. |

### P1 Regression Tests (`47/47`)

| RC ID | Lane | Test File | Deterministic Setup & Assertion |
|---|---|---|---|
| `RC608-P1-01` | `8A`+`7B` | `tests/wave7_audio_fades.test.ts` | Fresh boot (`worldLoaded=false`, `activeOverlays=[]`) and `Title -> Load Save` (`activeOverlays=["game_menu"]`, `worldLoaded=false`): assert `deriveAudioContexts` yields `music.inMenu === true` & `ambience.onTitleScreen === true`; once world loads & title closes, both flip `false`. |
| `RC608-P1-02` | `8A` | `tests/wave13_electron_recovery.test.ts` | Simulate (a) coalesced `restarted: true` handshake before `setOnReconnect` -> verify deferred delivery on `setOnReconnect`; (b) existing client + waiter on same `restarted: true` port -> verify only waiter binds; (c) `onSimCrashed` -> verify in-flight RPC rejects immediately with `transport_closed` and `isDisposed === true`; (d) crash during `ensureSharedGameDataLoaded` -> verify recovery banner not clobbered. |
| `RC608-P1-03` | `8A` | `tests/wave13_input_guards.test.ts` | Focus `<input type="range">`, `<input type="checkbox">`, `<input type="radio">`; assert `isTextInputElement === false` and `shouldSuppressHotkey({ key: "c" }) === false`; focus `<input type="text">` -> `true`. |
| `RC608-P1-04` | `8A` | `tests/wave13_input_guards.test.ts` | Type draft in `UncontrolledTextInput` with `onCommit` spy; press `Escape` -> assert input blurs and `onCommit` called `0` times. Dispatch `Escape` with `isComposing: true` -> assert `onCancelComposition` called and `blur()` NOT called. |
| `RC608-P1-05` | `8A` | `tests/wave13_esc_precedence.test.ts` | Open `lensMenuOpen`, `WindowIconRail` More, `AlertRow` overflow (incl. cleared 0-item state), `ObserverClockBar` Run-Until, or `Watchlist` beneath `SettingsModal` / locked tooltip / text input; press `Escape` -> assert topmost surface unwinds first, never background popover. |
| `RC608-P1-06` | `8A` | `tests/wave13_fullscreen_esc.test.ts` | Open `Character` panel then open `DaoDo`: assert `WindowHost` closes (`window-host-drawer` absent/inert). Arm inline confirm inside full screen -> press `F1` (Wiki) -> press `Escape` with body focus -> assert Wiki closes (no deadlock) and `confirmArmed === false`. |
| `RC608-P1-07` | `8A` | `tests/wave13_wasm_errors.test.ts` | Mock WASM `sim.step()` returning `{ kind: "error", error: { code: "pending_event", message: "..." } }`; assert worker replies `error.code === "invalid_command"` & `error.domainCode === "pending_event"`, never `"sim_fault"`. |
| `RC608-P1-08` | `8A` | `tests/wave13_l10n_zh.test.ts` | Load real `en.po` + `zh_CN.po`; call `trUiText("zh_CN", "Close", "Đóng")` and `trUiText("zh_CN", "Companions", "Đồng Hành")`; assert `"关闭"` (NOT `"亲密"`) and `"亲友"` (NOT `"随从"`). |
| `RC608-P1-09` | `8A` | `tests/wave13_l10n_zh.test.ts` | Assert `toNfc("\u{20041}\u{0300}") === "\u{20041}\u{0300}"` and `fold("\u{20041}\u{0300}") === "\u{20041}"` (parity with Rust `sim-core`). |
| `RC608-P1-10` | `8A`+`6` | `tests/wave13_session_queue.test.ts` | Assert `WORLD_REPLACE_COMMANDS.has("possess_npc") === true`; fire concurrent `postCommand` + `advanceSeason` + overlapping `onReconnect` -> assert strict FIFO execution, blocked during reconnect, and latest reconnect gen controls `reconnectingRef`. |
| `RC608-P1-11` | `8A` | `tests/wave13_tooltips.test.ts` | (a) Click button outside locked `WindowTooltipPortal` -> assert tooltip closes AND underlying button `onClick` receives `0` calls. (b) Switch drawer while `App` `TooltipLayer` is open -> assert `TooltipLayer` unmounts immediately. (c) Pending tooltip timeout -> assert no 2.5s reopen loop. |
| `RC608-P1-12` | `8A` | `tests/wave13_window_runtime.test.ts` | Call `ensureWindowClient({ autoImportWorld: true })`, dispose returned client, call again -> assert a fresh non-disposed client is acquired. |
| `RC608-P1-13` | `8A`+`1A`/`5C` | `tests/wave13_observer_overlays.test.ts` | Arm `Run Until (next_era)` -> advance 40 seasons without era change -> assert auto-stop at season 40 + `runUntilActive === false`. Feed `watched` with `target_kind: "npc"` -> assert visible in Spotlight, Watchlist Cultivators, and Journal. Feed `milestones`/`sandbox_enabled`/`arcs`/`memorials` -> assert rendered without casts. |
| `RC608-P1-14` | `8A` | `tests/wave13_god_mode.test.ts` | Assert all 10 `seeds.rs` IDs exist in `STORY_SEED_LOCALIZED` (`vi`/`zh_CN` != `en`) and map to non-generic banners. Type new target in `god-target-input` and click destructive op within `< 10ms` -> assert new target read synchronously and confirm key invalidated. |
| `RC608-P1-15` | `8A`+`1A`/`6` | `tests/wave13_save_menu.test.ts` | (a) No-world `Title -> Load Save -> Esc/Resume`: assert user returns to `TitleNewGameModal` (never blank map). (b) `playthrough_status === "ended"`: assert Save/Observer/Retire disabled. (c) Orphan OPFS `byte_len: 0` does not clobber server slot. (d) Desktop `readOpfsSlot` returning `null` never reads OPFS/`localStorage`; failed `deleteSaveSlot` surfaces error. |
| `RC608-P1-16` | `8A`+`1A`/`5C` | `tests/wave13_settings_modal.test.ts` | Open `SettingsModal` with persisted Retreat Wake `(false, false, 75)` -> assert hydrated; clear & type `"50"` without `1` snap-back; `max === 200`; `Reset to Defaults` resets Retreat Wake; drag slider & release + blur while `busy` -> assert thumb stays at draft value and only 1 `onPatchSettings` fires. |
| `RC608-P1-17` | `8A` | `tests/wave13_app_mount.test.ts` | Mount `App` with cached `settings.reduced_motion = true`, `colorblind = true`, and initial `mapSnapshot` -> assert `MapHostHandle` receives all 3 on initial mount. |
| `RC608-P1-18` | `8A` | `tests/wave13_places_overlay.test.ts` | Mount `PlacesPanelOverlay` with `"place:L12"` -> assert `place_detail("l12")` loads without `"No specific place"` banner; type `"250"` and click Fund within `< 10ms` -> submits `250`; type `"abc"` -> rejected with error, not `0`. |
| `RC608-P1-19` | `8B`+`5C` | `tests/wave13_daodo_glimpse.test.ts` | Load story-event `pending_way_glimpse` (with `way_id` / `offer`, no `offers` array): assert `DaoDoScreen` opens `"the_way"`, Unlock button renders for `pending_glimpse_way_id`, offer `Glimpse` buttons are disabled, and `pendingGlimpseLocal` syncs false after resolve. |
| `RC608-P1-20` | `8B`+`5A`/`5C` | `tests/wave13_fight_prep.test.ts` | Save offense + defense prep talismans on `"foreseen"` preset -> reopen `FormationBoard` -> assert both re-hydrate (by `item_id` or `template_id`); click Clear -> assert backend returns ok and re-hydrates empty. |
| `RC608-P1-21` | `8B` | `tests/wave13_beasts_insects.test.ts` | Render dormant insect colony -> click `"Wake & Deploy"` -> assert command is `op: "set_colony_mode", target_id: "combat"` (never `set_colony_deploy`). |
| `RC608-P1-22` | `8B` | `tests/wave13_beasts_insects.test.ts` | Render colony with `realm_index: null` -> assert `"Qi Refining"` / `"Luyện Khí"` does NOT appear. |
| `RC608-P1-23` | `8B`+`1A`/`5A`/`5C` | `tests/wave13_abode_rent.test.ts` | (a) `!has_abode`: assert both `"Claim Abode"` and `"Rent Residence"` buttons render. (b) `is_rented === true`: assert `"Raise Grade"` disabled and cave-abandonment warning absent. (c) `can_leave_abode === true`: assert `"Leave Abode"` succeeds against `handle_abode_op`. |
| `RC608-P1-24` | `8B`+`5A` | `tests/wave13_refining_sealing.test.ts` | Own 2 combat talismans + 1 utility talisman: assert Refining & Talismans pickers exclude utility/reserved/Phù Bảo; select talisman #2 -> `multi_begin` reserves talisman #2; click cancel -> dispatches `talisman_op: "cancel_sealing_job"` and clears job. |
| `RC608-P1-25` | `8B`+`1A`/`5A`/`5C` | `tests/wave13_talismans_unslot.test.ts` | Slotted combat talisman at `slot_index: 2` -> assert `btn-unslot-talisman-*` renders, guard change passes `slot_index: 2` (not `0`), and clicking Unslot clears slot cleanly. |
| `RC608-P1-26` | `8B`+`5C` | `tests/wave13_character_manuals.test.ts` | Unslot a starting Công Pháp with no inventory scroll -> assert it remains in `CharacterCongPhapEditor` via `data.known_manuals`; unlearned inventory scrolls do NOT appear in `<select>`; locked `"second"` slot hidden. |
| `RC608-P1-27` | `8B`+`1A`/`5C` | `tests/wave13_inventory_treasures.test.ts` | (a) Bound `dao_slip` (`attuned_way_id: "kiem"`) shows bound Way badge and dispatches `target_id: null` (succeeds without `way_mismatch`). (b) `dao_an` renders retired notice without dead sealed-relic `<select>`. |
| `RC608-P1-28` | `8B` | `tests/wave13_fight_sfx_budget.test.ts` | Start normal non-T3 fight -> spy on `createLiveCombatSfxMixer` & `loader.preloadMany`: assert `preloadStems` passed once, duplicate `preloadMany` removed, total preloaded SFX bytes `<= 6 MiB`. |
| `RC608-P1-29` | `8B` | `tests/wave13_fight_daodo_l10n_esc.test.ts` | Render `AutopsyPanel` -> assert zero raw dot-keys (`fight.*`) in `<BreakdownTable>`; render `FightScreen`/`FormationBoard`/`WayPanel`/`SideTreePanel`/`MasteryPopover`/`WayGlimpseModal` in `vi` & `zh_CN` -> assert localized labels; press `Escape` with `isComposing: true` or covering `SettingsModal` -> assert `8B` popovers do not swallow Escape. |
| `RC608-P1-30` | `8B` | `tests/wave13_daodo_benchmark.test.ts` | Mock `run_practice_fight` returning `win_code: "flight"` -> assert not tallied as a loss and `notifySharedRevision` invoked once on completion. |
| `RC608-P1-31` | `8B`+`5C` | `tests/wave13_beasts_insects.test.ts` | Include bound/reserved eggs & non-core items beyond index 500 -> assert excluded from egg/brood/feed selectors. |
| `RC608-P1-32` | `8B`+`1A`/`5C` | `tests/wave13_tribulation_prep.test.ts` | Stack of 10 `pha_canh` + 1 Phù Bảo + 1 reserved `pha_canh` -> assert `phaCanhCount === 10`; with 0 breakthrough pills selected/owned -> assert `checkbox-tribulation-talisman` disabled. |
| `RC608-P1-33` | `8C`+`5C` | `tests/wave13_market_cargo.test.ts` | Verify `MarketView.cargo_weight`/`cargo_capacity` match `market_eval`, and `computeCarryWeight` assigns `0` to `storage` and `1` to all other unplanted items (matching `market_eval.rs:219-227`). |
| `RC608-P1-34` | `8C`+`1A`/`5C` | `tests/wave13_market_detail.test.ts` | Bulk listing with `unit_value <= stock < priceLt` (`max_buy_qty = 1`): assert Buy enabled; when `max_buy_qty === 0` and player has ample LT, assert `"Out of stock"` (never `"Need 0 more"`). |
| `RC608-P1-35` | `8C` | `tests/wave13_market_sell_pawn.test.ts` | Standard non-black market with Tier-2 artifact + Phù Bảo in satchel: assert artifact dispatches `pawn_item` (0.55× quote) and Phù Bảo Private Collector (0.60× `Math.floor`) renders directly in `MarketSellTab`. |
| `RC608-P1-36` | `8C`+`5A` | `tests/wave13_auction_stage.test.ts` | (a) Click `Collect Claim Box` -> asserts `auction_id: null`. (b) Enter draft on auction A `lot_1`, switch to auction B `lot_1` -> draft does not bleed. (c) Submit bid, NPC raises `current_bid_lt` -> input updates to new `defaultBid`. (d) Cancel lot 0 -> remaining rows keep stable keys without `:${idx}`. |
| `RC608-P1-37` | `8C`+`1A` | `tests/wave13_barter_boot.test.ts` | Select uneven items (`give=80, take=100`), enter `playerBoot=20` (within 30% cap) -> assert `barter-boot-input` enabled and `barter_commit` dispatches `player_boot_lt: 20`. |
| `RC608-P1-38` | `8C`+`1A`/`5C` | `tests/wave13_relationships_tie.test.ts` | (a) Render tie with `debt_strength: 45, debt_lt: 0` -> assert `"Favour: 45"` and zero `"LT"` debt text. (b) Open `RelationshipsPanel` on foreign NPC `p99` -> assert `Co-Reside`, `Call Help`, `Errand`, `Adopt Disciple` hidden/disabled. |
| `RC608-P1-39` | `8C` | `tests/wave13_character_finder.test.ts` | (a) Bump `revision` and `worldKey` simultaneously -> assert new world rows load (no freeze). (b) Shrink `total` -> assert ghost rows pruned. (c) Search `"thien"` matching watched `"Thiên"` -> found via `fold()`. (d) Loaded `{0, 2}` -> `"Load more"` loads page `1`. (e) Open with `subject="Nguyễn"` -> pre-filters search. |
| `RC608-P1-40` | `8C`+`1A`/`5C` | `tests/wave13_succession_gates.test.ts` | (a) Post-death with `playthrough_mode: "one_life"` and `"sandbox"` -> assert `Pass Mantle` & `Default Heir` disabled (`modeBlocksContinue === true`). (b) Deity Transformation Lv 105 -> assert `can_retire_peacefully === false`. |
| `XCR-P1-01` | `5A`/`5C` | `crates/sim-session/tests/wave13_trib_replay.rs` | Run Heavenly Tribulation -> assert `TribulationDetailView.replay_fight_id` resolves cleanly via `ViewReq::FightPlayback` (never `not_found`). |
| `XCR-P1-02` | `5C` | `crates/sim-session/tests/wave13_abode_view.rs` | Assert `AbodeDetailView.price_mult` matches `cave_abode::price_mult`, non-formation works emit `max_level == grade.clamp(1,5)`, and fallback work IDs belong to `VALID_ABODE_WORKS`/`VALID_FORMATIONS`. |
| `XCR-P1-03` | `5C` | `crates/sim-session/tests/wave13_market_claimbox.rs` | Place won item under `owner_id = "claim:l35:p1"` -> assert `MarketView.claim_box_count == 1`. |
| `XCR-P1-04` | `3` | `crates/sim-world/tests/wave13_branch_join.rs` | Stand at Y200 branch hall `l1` (`hall_of: "thuy_vi"`) -> assert `join_sect` succeeds (not `wrong_location`). |
| `XCR-P1-05` | `1A`/`5C` | `crates/sim-session/tests/wave13_sect_vassals.rs` | Inspect overlord sect `s1` on Y200 -> assert all active vassals appear in `SectView.diplomacy` with `is_vassal == true`. |
| `XCR-P1-06` | `3`/`5C` | `crates/sim-session/tests/wave13_sect_treasury_shop.rs` | Inspect active Y200 sects -> assert `SectView.treasury_shop` is non-empty via `treasury_stock_for` and purchasable via `buy_item_cmd`. |
| `XCR-P1-07` | `5B`/`6` | `crates/sim-session/tests/wave13_save_year.rs` + `apps/desktop/tests/save_slots.test.mjs` | Save manual slot at `Y1203` with custom label `"Golden Core"` -> reload `listSaveSlots()` -> assert `slot.year === 1203` (not `0`). |

---

## 9. Tight-LOC Split Watchlist (`<= 600` TS/TSX/MJS Hard Cap)

All 31 `RC6_08` files at `>= 500` LOC (verified live). Any file with **`<= 45` LOC headroom** that receives Wave 13 edits **MUST** extract a helper module BEFORE patching.

| Priority | Sub-Lane | File (`v2/apps/web/...`) | Live LOC | Headroom | Mandatory Pre-Edit Split Plan |
|---|---|---|---:|---:|---|
| **CRITICAL** | `8C` | `scripts/smoke_3browser_wasm.mjs` | **598** | **2** | Extract Playwright page-event / assertion runner into `scripts/smoke_3browser_runner.mjs` (~180 LOC) before adding `requestfailed` (`RC608-P2-38`). |
| **CRITICAL** | `8B` | `src/ui/windows/fight/FightScreen.tsx` | **594** | **6** | Extract playback loop / audio-sync / hotkey hooks into `fight/use_fight_playback.ts` (~180 LOC) before `RC608-P0-04`/`P1-28`/`P1-29`/`P2-22`. |
| **CRITICAL** | `8B` | `src/ui/windows/dao_do/DaoDoScreen.tsx` | **588** | **12** | Extract session bootstrap / subject-reset / keyboard effects into `dao_do/use_dao_session.ts` (~160 LOC) before `RC608-P0-02`/`P1-19`/`P1-29`. |
| **HIGH** | `8A` | `src/l10n/l10n.ts` | **574** | **26** | Extract `ensureReverseEnLookup` + ambiguity filter (`RC608-P1-08`) into `l10n/reverse_lookup.ts` (~90 LOC). |
| **HIGH** | `8A` | `src/ui/components/window_runtime.ts` | **573** | **27** | Extract LRU `viewCache` / `tooltipCache` store (`RC608-P2-16`) into `components/window_cache.ts` (~120 LOC). |
| **HIGH** | `8A` | `src/ui/hud/use_world_session.ts` | **570** | **30** | Extract unified mutation queue & reconnect coordinator (`RC608-P1-02`/`P1-10`) into `hud/session_mutation_queue.ts` (~140 LOC). |
| **HIGH** | `8B` | `src/ui/windows/fight/FormationBoard.tsx` | **569** | **31** | Extract prep-talisman panel + localized labels (`RC608-P1-20`/`P1-29`) into `fight/FormationPrepPanel.tsx` (~130 LOC). |
| **HIGH** | `8A` | `src/ui/tooltip/TooltipLayer.tsx` | **567** | **33** | Extract positioning / pending-timeout / `aria-describedby` helpers (`RC608-P1-11`/`P2-12`) into `tooltip/tooltip_layout.ts` (~130 LOC). |
| **HIGH** | `8B` | `src/ui/windows/character/CharacterTabs.tsx` | **566** | **34** | Extract `buildLineageGraph` (`RC608-P2-27`) into `character/character_lineage.ts` (~140 LOC). |
| **HIGH** | `8B` | `src/ui/windows/character/CharacterOverviewTab.tsx` | **556** | **44** | Watch; do not grow above 575 LOC. |
| **HIGH** | `8B` | `src/ui/windows/fight/fight_dashboard_data.ts` | **555** | **45** | Extract localized fight verdict/log strings (`RC608-P1-29`) into `fight/fight_l10n.ts` (~140 LOC). |
| **MEDIUM** | `8A` | `src/ui/shell/shared_session.ts` | **553** | **47** | Watch during `RC608-P1-02`/`P2-20`; extract `SHARED_CORE_DATA_FILES` if nearing 575. |
| **MEDIUM** | `8A` | `src/ui/overlays/GameMenuOverlay.tsx` | **552** | **48** | Extract save-slot merge/action handlers (`RC608-P1-15`/`P3-08`) into `overlays/game_menu_actions.ts` if >570. |
| **MEDIUM** | `8A` | `src/App.tsx` | **549** | **51** | Watch during `RC608-P0-01`/`P1-11`/`P1-17`/`P2-17`/`P2-19`; extract `useMapHostMount` if >570. |
| **MEDIUM** | `8A` | `src/ui/shell/ShellWindowHosts.tsx` | **546** | **54** | Watch during `RC608-P0-01`/`P1-06`/`P2-02`/`P2-19`. |
| **MEDIUM** | `8A` | `src/ui/overlays/GodModeDrawer.tsx` | **542** | **58** | Extract op-parameter form (`RC608-P1-14`/`P2-08`) into `overlays/GodModeOpForm.tsx` if >570. |
| **MEDIUM** | `8A` | `src/ui/widgets/HistoricalChartCanvas.tsx` | **541** | **59** | Watch during `RC608-P2-12`/`P3-07`. |
| **MEDIUM** | `8C` | `src/ui/windows/barter/route.tsx` | **540** | **60** | Watch during `RC608-P1-37` (bidirectional boot UI). |
| **WATCH** | `8A`/`8B`/`8C` | `port_protocol.ts` (538, `8A`), `market/route.tsx` (533, `8C`), `character_finder/route.tsx` (530, `8C`), `sect/route.tsx` (526, `8C`), `tribulation/route.tsx` (526, `8B`), `LineageTreeCanvas.tsx` (526, `8A`), `HudOverlaysMount.tsx` (525, `8A`), `provinces/route.tsx` (516, `8C`), `market_helpers.ts` (511, `8C`), `succession/route.tsx` (509, `8C`), `PlacesPanelOverlay.tsx` (507, `8A`), `po_parser.ts` (502, `8A`), `EventDialogueModal.tsx` (500, `8A`) | 500–538 | 62–100 | Keep each `<= 580` LOC after Wave 13 edits; extract helpers rather than crossing `600`. |
