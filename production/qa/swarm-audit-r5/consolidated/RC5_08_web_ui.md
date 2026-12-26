# Round 5 Root-Cause Interrogation & Consolidation — Lane RC5_08 (Web UI & 24 Windows / 42 Screens)

RAW_INPUT: P0=12 P1=95 P2=92 P3=50
ROOT_CAUSES: P0=12 P1=52 P2=44 P3=24 FALSE_POSITIVES=4 DUPLICATES_MERGED=113

- **Breakdown:** `132` verified root causes = `119` Web UI `RC508-*` (`8A=57`, `8B=34`, `8C=28`) + `13` Cross-Crate-Only `XCR-*` (`Rust=10`, `RC5_07=3`). Arithmetic check: `132 + 4 + 113 = 249 === 12 + 95 + 92 + 50`.
- **Sources Interrogated (12 reports):** Primary (`R5_N17`, `R5_H17`, `R5_N18`, `R5_H18`, `R5_N19`, `R5_H19`, `R5_N20`, `R5_H20`: `212` raw) + Cross-cutting Web UI/wire items (`R5_X04`: `21`, `R5_X01`: `10`, `R5_N01`: `5`, `R5_N15`: `1`).
- **Static Hygiene Baseline (verified live across 286 web files):** `0` files `> 600` LOC; `0` raw `#hex` literals in RC5_08 non-theme files. All Wave 12 patches MUST preserve `<= 600` LOC per file and zero raw `#hex` outside `theme/`.

---

## 1. Wave 12 Strictly Disjoint Sub-Lanes & Tight-LOC Watchlist

Zero files are shared across `8A`, `8B`, `8C`. Every `RC508-*` ID maps to exactly one sub-lane; cross-lane symptoms (e.g., `X01-11` FX scroll stage, `X04-P0-08` Cong Phap, `X04-P1-05` toggles, `X04-P1-08` command wiring) are cleanly partitioned so each sub-lane edits ONLY its own directories.

| Sub-Lane | Exclusive Ownership Scope | RC508 Counts | Total |
|---|---|---|---|
| **`8A`** | `App.tsx`, `main.tsx`, `vite-env.d.ts`, `client/**`, `l10n/**`, `theme/**`, `ui/shell/**`, `ui/hud/**`, `ui/turn/**`, `ui/input/**`, `ui/outliner/**`, `ui/{components,widgets,overlays,settings,tooltip}/**` *(excl. `MapBottomBar.tsx`, `MapLensPopover.tsx`, `MapContextMenu.tsx` owned by `RC5_07`)* | `P0=4, P1=17, P2=23, P3=13` | **57** |
| **`8B`** | 9 Cultivation/Combat/Craft window dirs: `ui/windows/{abode,beasts,character,dao_do,fight,inventory,refining,talismans,tribulation}/**` | `P0=2, P1=18, P2=10, P3=4` | **34** |
| **`8C`** | 15 World/Econ/Social/Ref window dirs: `ui/windows/{auction,barter,character_finder,codex,economy,market,news,provinces,quests,rankings,relationships,sect,succession,wiki,world_legends}/**` + `scripts/smoke_3browser_*.mjs` | `P0=3, P1=11, P2=8, P3=6` | **28** |

### Pre-Edit Tight-LOC Headroom Watchlist (`>= 550` LOC — Extract Helper Before Patching)
- **`8A`:** `overlays/EventDialogueModal.tsx` (592), `client/port_protocol.ts` (576), `hud/use_world_session.ts` (571), `client/wasm_worker.ts` (566), `overlays/GameMenuOverlay.tsx` (565), `widgets/HistoricalChartCanvas.tsx` (564), `components/window_runtime.ts` (559).
- **`8B`:** `fight/FightScreen.tsx` (599), `dao_do/DaoDoScreen.tsx` (582), `fight/FormationBoard.tsx` (580), `character/CharacterTabs.tsx` (571), `abode/route.tsx` (568), `fight/fight_dashboard_data.ts` (551).
- **`8C`:** `market/route.tsx` (574), `sect/route.tsx` (571), `succession/route.tsx` (562).

---

## 2. Verified Web UI Root Causes — P0 (`RC508-P0-01` .. `RC508-P0-09`)

### `RC508-P0-01` [`8A`] — Modal Z-Index Inversion Buries Core Modals Behind `EventDialogueModal` + Unscoped `1`–`9` Choice Hotkeys & Inline `perk_picker` Gaps
- **Raw Sources (4):** `N18-P0-1` *(primary)*, `N20-P1-06`, `H18-P2-6`, `H18-P3-5` *(3 merged)*.
- **Locations:** `ui/overlays/EventDialogueModal.tsx:63,195-218,534-549`, `ui/overlays/GameMenuOverlay.tsx:71`, `ui/overlays/TitleNewGameModal.tsx:54`, `ui/settings/SettingsModal.tsx:32`, `ui/overlays/CompanionMaterialPicker.tsx:59`.
- **Root Cause:** `EventDialogueModal` renders at `zIndex: 86`, above `GameMenuOverlay` (`82`), `TitleNewGameModal` (`84`), `SettingsModal` (`80`), and `CompanionMaterialPicker` (`85`). Clicking `btn-event-menu` opens `GameMenuOverlay` invisibly behind the event modal and traps focus. Simultaneously, `EventDialogueModal`'s `window` keydown listener (`195-218`) fires `1`–`9` choices even when another modal sits on top, omits IME (`isComposing`/`keyCode === 229`), `HTMLSelectElement`, and `isContentEditable` guards, and its inline `perk_picker` branch (`534-549`) omits rarity badges/hints and `data-testid` on the Claim button. *(Note: `assets/data/character_edges.json` has 0 perk IDs matching `/^perk_\d+$/`, so that guard does not block live perks, but should align with `PerkPickerOverlay`.)*
- **Concrete Fix Spec:** (1) Extract `EventDialogueModal` inline `perk_picker`/choice helpers first (`592` LOC -> `<= 520` LOC). (2) Establish monotonic modal z-index ladder via CSS vars in `theme/rosewood.css` or overlay constants: `EventDialogueModal` `78` < `CompanionMaterialPicker` `82` < `TitleNewGameModal` `84` < `GameMenuOverlay` `86` < `SettingsModal` `88`. (3) Gate `EventDialogueModal`'s `1`–`9` keydown handler on `isTopmostOverlay("event_modal")`, `!ev.isComposing && ev.keyCode !== 229`, `!ev.ctrlKey && !ev.metaKey && !ev.altKey`, and target not `INPUT`/`TEXTAREA`/`SELECT`/`isContentEditable`. (4) Align inline `perk_picker` with `PerkPickerOverlay` (rarity badge, hint text, `data-testid="perk-claim-btn"`).

### `RC508-P0-02` [`8A` + Handoff `RC5_07`] — `AudioRuntime.worldCtx.onTitleScreen` Never Cleared on Campaign Start, Trapping Music in `menu` & Silencing Ambience
- **Raw Sources (1):** `X01-01` *(primary)*.
- **Locations:** `ui/hud/TopHudBar.tsx:166-170`, `ui/shell/use_shell_media.ts:186-189`, `ui/shell/shell_nav_effects.ts:81-85`. *(Companion `RC5_07`: `audio/audio_runtime.ts:214`.)*
- **Root Cause:** `AudioRuntime` initializes `worldCtx = { onTitleScreen: true }`, and `shell_nav_effects.ts` combines `worldCtx.onTitleScreen || shell.onTitleScreen`. Neither `TopHudBar.tsx:166-170` nor `use_shell_media.ts:186-189` ever passes `onTitleScreen: false` to `updateAudioWorldContext()`, so `onTitleScreen` stays permanently `true` after closing `TitleNewGameModal`, locking `MusicDirector` in `menu` and muting 4/5 ambience layers.
- **Concrete Fix Spec:** Pass explicit `onTitleScreen: titleOverlayOpen || !worldLoaded` in `use_shell_media.ts:186-189` and `TopHudBar.tsx:166-170`, and stop OR-ing stale `worldCtx.onTitleScreen` over `shell.onTitleScreen` in `shell_nav_effects.ts:81-85`. Pair with `RC5_07` fix in `audio/audio_runtime.ts:214`.

### `RC508-P0-03` [`8A` + Handoff Desktop] — Electron Crash-Recovery Boot Race Drops Coalesced Port, Double-Closes/Rebinds Unclaimed Ports & Accepts Non-`"sim-"` Nonces
- **Raw Sources (5):** `X04-P0-02` *(primary)*, `N17-P1-01`, `H17-P1-2`, `N17-P1-02`, `H17-P2-6` *(4 merged)*.
- **Locations:** `client/electron_client.ts:92-118,225-260,303-328`. *(Companion Desktop: `v2/apps/desktop/src/main/ipc-handlers.ts:130-136`.)*
- **Root Cause:** (1) During crash recovery, Electron main coalesces `ttd:request-sim-port(nonce)` and sends `{ restarted: true, nonce }`. `handleSharedSimPortMessage` (`electron_client.ts:92-94`) returns early whenever `restarted === true` **before** checking `portWaitersByNonce.get(msgNonce)`, hanging `acquireElectronSimPort()` until its 10 s timeout (shorter than main's 15 s restart budget) and leaking the port. (2) Unclaimed non-restarted ports (`101-118`) are closed without adding to `claimedHandshakePorts`, allowing `onPortRebind` (`303-328`) on the exact same `window` message event to rebind the live client onto the closed port. (3) Non-`"sim-"` string nonces return `null` from `parseSimNonceSeq`, bypassing stale-sequence rejection.
- **Concrete Fix Spec:** (1) Check `portWaitersByNonce.get(msgNonce)` **before** branching on `restarted === true`; if a waiter matches, deliver the port, add it to `claimedHandshakePorts`, and return. (2) Always add any closed/dropped port to `claimedHandshakePorts` so `onPortRebind` ignores it. (3) Reject non-`"sim-<seq>-..."` nonces when a `"sim-"` sequence is already established, and align handshake timeout (`>= 20_000` ms) with Desktop's 15 s restart window.

### `RC508-P0-04` [`8A` + Handoff Desktop] — `port_protocol` & `window_runtime` Strip `domainCode` + Electron Native Save-Slot & Steam Cloud IPC Completely Unwired
- **Raw Sources (4):** `X04-P0-05` *(primary)*, `N17-P1-03`, `H17-P1-1`, `H17-P3-2` *(3 merged)*.
- **Locations:** `client/port_protocol.ts:43-46,141-158`, `ui/components/window_runtime.ts:378-404`, `vite-env.d.ts:10-18`, `ui/overlays/game_menu_storage.ts:1-355`, `ui/overlays/GameMenuOverlay.tsx:272,532`. *(Companion Desktop: `sim-process.js`, `preload/index.ts:79-101`.)*
- **Root Cause:** (1) `normalizeSimError` (`port_protocol.ts:141-158`) drops `raw.domainCode` on Electron `code === "invalid_command"` errors and maps WASM domain refusals to `"sim_fault"`, while `window_runtime.ts:378-404` drops `domainCode` from `WindowCommandResult`, breaking Electron `GameMenuOverlay` slot deletion & `not_at_pinnacle` checks (`272, 532`). (2) `vite-env.d.ts:10-18` omits 9 preload methods (`listSaveSlots`, `readSaveSlot`, `writeSaveSlot`, `deleteSaveSlot`, `verifyCloudSaves`, `pollSteamInput`, `unlockAchievement`, `isOverlayActive`, `quit`) and `game_menu_storage.ts` writes only browser OPFS/localStorage, never calling native Electron save-slot IPC.
- **Concrete Fix Spec:** (1) Extract helper from `port_protocol.ts` (`576` LOC) and `window_runtime.ts` (`559` LOC) if needed. Preserve `domainCode` through `WireTransportError` -> `SimError` -> `WindowCommandResult.errorCode`, classifying WASM domain errors as `"invalid_command"` with `domainCode` (never `"sim_fault"`). (2) Declare all 9 preload methods on `DesktopBridge` in `vite-env.d.ts` (matching `preload/index.ts:79-101`) and remove `Reflect.get`/`DesktopBridgeExtended` hacks. (3) In `game_menu_storage.ts`, route `list/read/write/delete` through `window.ttdDesktop.*SaveSlot` whenever running under Electron, keeping OPFS/localStorage as browser fallback.

### `RC508-P0-05` [`8B` + Handoff Rust `sim-api`/`sim-session`] — `DaoDoScreen` Loses `has_pending_glimpse` Across Remount/Reload, Permanently Softlocking `glimpse_waiting`
- **Raw Sources (2):** `N19-P0-1` *(primary)*, `H19-P1-01` *(1 merged)*.
- **Locations:** `ui/windows/dao_do/DaoDoScreen.tsx:54-56,390-420`, `ui/windows/dao_do/WayPanel.tsx:96-135`, `ui/windows/dao_do/WayGlimpseModal.tsx:310-440`. *(Companion Rust: `sim-api/src/view_dao.rs` `DaoDoView`, `sim-session/src/views/dao.rs`.)*
- **Root Cause:** `DaoDoView` in `sim-api` does not emit `has_pending_glimpse` (verified in `view_dao.rs`). `DaoDoScreen.tsx:54` casts `(state as { has_pending_glimpse?: boolean })?.has_pending_glimpse` and falls back to transient component state that vanishes on remount, reload, or `dao_slip` use. Once lost, the Confirm Unlock / Decline Glimpse controls never render while every season-advance and Dao command rejects with `glimpse_waiting`.
- **Concrete Fix Spec:** (1) Consume `DaoDoView.has_pending_glimpse` (and optional `pending_glimpse_way_id`/`pending_glimpse_slot`) once added by Rust handoff. (2) Add immediate client-side recovery: if ANY command inside `DaoDoScreen` returns `errorCode === "glimpse_waiting"` (or `message` contains `"glimpse_waiting"`), automatically flip local `pendingGlimpseDetected = true` and open the pending-glimpse resolution banner/modal so Decline / Confirm Unlock is always reachable even on legacy saves/builds. (Extract helper from `DaoDoScreen.tsx` at `582` LOC first.)

### `RC508-P0-06` [`8C` + Handoff Rust `sim-api`/`sim-session`] — `SectTreasuryShop` Ignores `sects_teaching.cong_phap`, Never Calls `sect_learn_manual`, & Duplicates Diagrams at Hardcoded `60 * grade`
- **Raw Sources (2):** `H20-P2-02` *(primary, promoted via `X04-P0-08`)*, `X04-P3-02` *(1 merged)*. *(Paired with `RC508-P0-07` in `8B`.)*
- **Locations:** `ui/windows/sect/SectTreasuryShop.tsx:50-190,260-310`. *(Companion Rust: `sim-api/src/view_world.rs` `SectView`, `sim-session/src/actions/sects_shop.rs:41,269`.)*
- **Root Cause:** `SectTreasuryShop.tsx` loads only `sects_teaching.json`'s `sects` formation-diagram array, completely ignoring `sects_teaching.cong_phap` manuals, never dispatching `Command::SectLearnManual { manual_id }` (0 UI callers in repo), and reusing the exact same formation diagrams as fallback `Sect Treasury Shop` stock with hardcoded `costLt: 60 * Math.max(1, grade)` instead of server-emitted `SectView.treasury_shop`.
- **Concrete Fix Spec:** (1) Parse `sects_teaching.json`'s `cong_phap` section (or consume server `SectView.cong_phap_manuals` / `treasury_shop` once Rust emits them) and render a dedicated **Cultivation Manuals (Công Pháp)** section in Scripture Pavilion wired to `dispatchWindowCommand({ kind: "sect_learn_manual", manual_id })` with real rank/contrib/realm requirements. (2) Remove the formation-diagram fallback from `Sect Treasury Shop` and hardcode-free `60 * grade` pricing; render server `data.treasury_shop` entries or an honest empty state if none are stocked.

### `RC508-P0-07` [`8B` + Handoff Rust `sim-api`] — `CharacterTabs` Renders Cong Phap Slots Read-Only With Zero `set_cong_phap_slot` UI Wiring
- **Raw Sources (1):** `X04-P0-08` *(primary — `8B` half; paired with `RC508-P0-06` in `8C`)*.
- **Locations:** `ui/windows/character/CharacterTabs.tsx:285-335`. *(Companion Rust: `sim-api/src/view_character.rs` `CharacterView` known manuals list.)*
- **Root Cause:** Verified via codebase scan: `set_cong_phap_slot` has `0` callers anywhere in `v2/apps/web/src/`. `CharacterTabs.tsx:304` displays equipped Cong Phap manuals as static cards with no equip/swap/clear controls, making all Cong Phap slot progression dead end-to-end.
- **Concrete Fix Spec:** Extract helper from `CharacterTabs.tsx` (`571` LOC) before editing. For `data.is_player`, add slot equip/swap/clear `<select>` + Apply button per Cong Phap slot (Main / Aux) dispatching `dispatchWindowCommand({ kind: "set_cong_phap_slot", slot, manual_id })`, populated from `CharacterView.known_manuals` (Rust handoff) with fallback to `data.cong_phap` + `inventory` learned manuals.

### `RC508-P0-08` [`8C` + Handoff Rust `sim-session`] — Succession Post-Death Softlock: Missing `end_playthrough { retire_peacefully: false }` / Reincarnate Exit & Dead Error/Loading State
- **Raw Sources (2):** `N20-P0-02` *(primary)*, `H20-P1-09` *(1 merged; cross-ref `X04-P1-11` & `X01-11` `succession` FX stage)*.
- **Locations:** `ui/windows/succession/route.tsx:258-286,385-505`. *(Companion Rust: `sim-session/src/actions/observer.rs:41-103`, `actions/story_life.rs:178-190`, `actions/world_misc.rs:256-275`.)*
- **Root Cause:** (1) On player death (`data.post_death === true`), `succession/route.tsx` offers ONLY `succeed_life` (fails with `continue_not_enabled` when `playthrough_mode === "mortal"`, or disabled when `heirs.length === 0` or karma insufficient), `detach_observer` (rejected by `observer.rs` on stale pending modals or unavailable when `!can_detach_observer`), and `finalize_sandbox_death` (sandbox only). It exposes **zero** `"End Life / Reincarnate"` button calling `end_playthrough { retire_peacefully: false }`, and no `"New Game / Title"` fallback — softlocking the player on the locked full-screen hall. (2) When `query.error !== null` or `query.loading` stalls while `post_death` locked, `succession/route.tsx` renders no Retry or Escape/Title exit button. (3) `fxStageRef` (`258-270`) attaches `NonCombatFxController` to the scrolling `overflowY: "auto"` div (`X01-11`).
- **Concrete Fix Spec:** Extract a `SuccessionActionBar.tsx` component first (`succession/route.tsx` is `562` LOC). (1) When `data.post_death`, always render an armed **"End Playthrough / Begin New Life"** action invoking `dispatchWindowCommand({ kind: "end_playthrough", retire_peacefully: false })` (and exiting to Title / New Game modal on success), plus an explicit explanation when `succeed_life` is unavailable due to non-continue mode. (2) Render a Retry button + Return to Title fallback inside the `query.error !== null` state so post-death lock can never strand the player. (3) Move `fxStageRef` onto a non-scrolling outer `position: relative; height: 100%; overflow: hidden` wrapper with an inner `overflowY: "auto"` scroll container (`X01-11`).

### `RC508-P0-09` [`8C` + Handoff Rust `sim-session`] — Dead `Petition Thiên Xu` (Wrong Arg Field), Unrestricted `Vassal` Without `demand_tribute`, & `Starter Companion` Omitting `insect_brood`
- **Raw Sources (3):** `X04-P0-07` *(primary — Sect `Petition Thiên Xu` half; Market Shadow Lots -> `RC508-P1-37`, Quest `Locate` -> `RC508-P1-44`)*, `N20-P1-10`, `H20-P2-03` *(2 merged; cross-ref `X04-P1-08` Sect sub-actions)*.
- **Locations:** `ui/windows/sect/SectActionDialogs.tsx:167-185,205-245`, `ui/windows/sect/SectTreasuryShop.tsx:249-266`. *(Verified Rust: `actions/world_misc.rs:171-175`, `actions/world_misc_sect.rs:53-59,277-320,434-460`.)*
- **Root Cause:** (1) `SectActionDialogs.tsx:226` sends `{ op: "use_sect_lever_petition_thien_xu", target_id: data.sect_id, aux_id: null }`, whereas `world_misc.rs:174` passes **`aux_id`** (not `target_id`) as the aggressor sect ID to `op_petition_thien_xu`, and the button is even enabled for `thien_xu` itself. (2) `SectActionDialogs.tsx:167-180` shows `"Vassal"` (`use_sect_lever_vassal`) on every non-vassal diplomacy row, omits `aux_id: "demand_tribute"` vs `"reassure"` choice (always sending `aux_id: null`), and exposes `Challenge Head`/`Claim Succession`/`Atone Expulsion` without eligibility checks (`!isLeader`, vacancy, expulsion status). (3) `SectTreasuryShop.tsx:254-262` hardcodes `aux_id: null` on `buy_sect_starter_companion`, making `"insect_brood"` unreachable (`world_misc_sect.rs:53-59`).
- **Concrete Fix Spec:** (1) Add an aggressor-sect selector (from `data.diplomacy` rivals/wars excluding self and `thien_xu`) and send `aux_id: aggressorSectId` on `use_sect_lever_petition_thien_xu`; disable when `data.key === "thien_xu"`. (2) Gate vassal lever buttons to rows where `rel.status` indicates vassalage (`vassal`/`tributary`) and expose both **Demand Tribute** (`aux_id: "demand_tribute"`) and **Reassure** (`aux_id: "reassure"`). Gate `Challenge Head` (`!isLeader`), `Claim Succession`, and `Atone Expulsion` (`expelled` state/tooltip). (3) Add `Beast Egg` (`aux_id: "beast_egg"`) vs `Insect Brood` (`aux_id: "insect_brood"`) selector on `buy_sect_starter_companion`.

---

## 3. Verified Web UI Root Causes — P1 (`RC508-P1-01` .. `RC508-P1-46`)

### Sub-Lane `8A` — Shell, Client, HUD, Overlays, Settings, Tooltips (`RC508-P1-01` .. `RC508-P1-17`)

- **`RC508-P1-01` [`8A`]** — `Escape` Dismisses Blocking Z7 Modals Over `refining` + Unwired `RefiningWindow` Esc Unwind (`result_card_open`, `confirm_armed`).
  - *Raw (3):* `N17-P1-04`, `N17-P3-03`, `H17-P2-1`.
  - *Loc:* `ui/hud/use_shell_hotkeys.ts:152-153,176-190,244-253`.
  - *Root Cause & Fix:* `tooltipFirst` evaluates `true` for `fullScreenKind === "refining"` even when `hasZ7Overlay` is true, routing `Escape` past the Z7 blocker guard and closing `event_modal`/`perk_picker`; meanwhile `result_card_open` and `confirm_armed` are never passed to `routeEsc()`. Guard `tooltipFirst` with `!hasZ7Overlay`, never dismiss blocking Z7 modals on `Escape`, and wire `refining` result-card / confirm-armed state through `full_screen_bridge.ts` into `routeEsc()`.

- **`RC508-P1-02` [`8A`]** — Post-Death Succession Lock Races & Unsynced `hideMortalVitals` (`MP-33`) + Fight↔Dao Do Unnecessary Map Remount.
  - *Raw (3):* `N17-P1-05`, `H17-P1-3`, `N20-P1-05` *(+ `App.tsx` half of `X01-19`)*.
  - *Loc:* `ui/shell/full_screen_host.ts:175,219-227`, `ui/shell/shell_nav_effects.ts:221-226`, `ui/shell/ShellWindowHosts.tsx:503`, `App.tsx:225-229,327-350`.
  - *Root Cause & Fix:* `set_back_visible(true)` clears `postDeathSuccession` with no `kind === "succession"` guard (so `FightScreen` unmount unlocks post-death Succession); `set_back_visible(false)` does not set `postDeathSuccession = true` while `ShellWindowHosts.tsx:503` omits `onSetPostDeathLock`, leaving `App.tsx:225-229` `hideMortalVitals = false` (`MP-33`); `shell_nav_effects.ts:221` hardcodes `postDeath=false` and same-kind `open` overwrites lock; post-death lock swallows `Inspect`/`LineageTree` navigation clicks to `character`. Fix reducer to guard `set_back_visible` by `kind`, default `open("succession")` fail-closed (`postDeathSuccession` preserved until explicitly cleared), wire `onSetPostDeathLock` in `ShellWindowHosts.tsx`, allow read-only `character` panel peek or keep `hideMortalVitals = isPostDeathSuccession`, and avoid remounting the map when swapping directly between two full-screen kinds (`fight` ↔ `dao_do`).

- **`RC508-P1-03` [`8A` + Handoff Rust `sim-session`]** — `TravelerFilter` Reads/Writes `.mortal` Instead of `.observer` in Non-Detached Observer Mode.
  - *Raw (2):* `N17-P1-06`, `N01-P1-2`.
  - *Loc:* `ui/hud/use_world_session.ts:335-338`, `App.tsx:314-325,375-379`. *(Companion Rust: `sim-session/src/host_views.rs:355-359`.)*
  - *Root Cause & Fix:* Web UI picks `.mortal` whenever `hasPlayer` is true, ignoring `observerModeActive` and `summary.observer_mode`, while `host_views.rs:355` checks `session.playthrough_mode == "observer"`. Select the `.observer` slot whenever `observerModeActive || Boolean(summary?.observer_mode) || !hasPlayer` (matching `host_views.rs` after Rust aligns `observer_mode` / `playthrough_mode`).

- **`RC508-P1-04` [`8A`]** — Transient `busyRef` Collision Kills Auto-Advance (`observerRunning`); Missing `worldLoaded`/`SeasonPauseBanner`/Formula A Pacing & Tooltip Cleanup.
  - *Raw (3):* `N17-P1-08`, `H17-P2-2`, `N17-P2-10`.
  - *Loc:* `ui/hud/use_world_session.ts:523-526`, `App.tsx:250-282`.
  - *Root Cause & Fix:* `advanceSeason()` returns `false` on a transient `busyRef.current` collision, which `App.tsx`'s timer treats as a stop condition and kills `observerRunning`. Furthermore, `canAutoAdvanceRef` omits `worldLoaded` (`living_count > 0`) and `SeasonPauseBanner` open state, uses a fixed `setInterval` instead of v1 Formula A post-completion delay, and `handleNextSeason` never calls `closeAllWindowTooltips()`. Return `"busy"` vs `"stopped"` tri-state from `advanceSeason()`, schedule the next tick after completion (v1 Formula A), gate on `worldLoaded && !pauseBannerOpen && !hasBlockingModal`, and call `closeAllWindowTooltips()` at the start of `handleNextSeason`.

- **`RC508-P1-05` [`8A`]** — `ensureSharedGameDataLoaded` / `ensureSharedWorldLoaded` Race Under StrictMode/Reconnect Falsely Marks `sharedDataLoaded = true`.
  - *Raw (1):* `N17-P1-09`.
  - *Loc:* `ui/shell/shared_session.ts:375-505`.
  - *Root Cause & Fix:* Concurrent calls or a client reconnect while loading can clear `sharedDataPromise = null` / `sharedWorldPromise = null` and set `sharedDataLoaded = true` for a stale client instance. Tag in-flight promises and loaded flags by `client` identity (`WeakMap<PortGameClient, ...>` or monotonic `clientEpoch`) and only commit `loaded = true` / clear in-flight when `activeEpoch === myEpoch`.

- **`RC508-P1-06` [`8A`]** — `suspend_for_wiki` Ignores `FULL_SCREEN_F1_LOCKED_KINDS` & Async `loadByKind("wiki")` Races Push Wiki Over Locked Full Screens.
  - *Raw (2):* `N17-P1-10`, `H17-P2-5`.
  - *Loc:* `ui/shell/full_screen_host.ts:175-191`, `ui/shell/shell_nav_effects.ts:242-255`, `ui/shell/ShellWindowHosts.tsx:212-227`, `ui/hud/use_shell_hotkeys.ts:288-299`.
  - *Root Cause & Fix:* `suspend_for_wiki` does not check `FULL_SCREEN_F1_LOCKED_KINDS` (`succession` post-death, `tribulation`, `fight`), and all 3 async `loadByKind("wiki").then(...)` paths do not re-check lock/active full-screen state after `await`. Reject `suspend_for_wiki` inside the reducer when the active full screen is locked/F1-locked, and capture a monotonic nav generation token before `await` in all 3 callers, aborting if generation changed or a lock became active.

- **`RC508-P1-07` [`8A`]** — `dispatchWindowCommand` Bypasses `useWorldSession` Serialization Queue & `WORLD_REPLACE_COMMANDS` Reset.
  - *Raw (1):* `X04-P1-09`.
  - *Loc:* `ui/components/window_runtime.ts:378-420`, `ui/hud/use_world_session.ts:201-215`.
  - *Root Cause & Fix:* Window routes calling `dispatchWindowCommand` post straight to the raw `PortGameClient`, bypassing `useWorldSession.postCommand`'s `commandQueueRef` serialization and `WORLD_REPLACE_COMMANDS` cache/drawer/tooltip reset. Route `dispatchWindowCommand` through the registered session `postCommand` handler (extracting helper from `use_world_session.ts` at `571` LOC / `window_runtime.ts` at `559` LOC).

- **`RC508-P1-08` [`8A`]** — `PlacesPanelOverlay` Province & Site Selector Locked in Snap-Back Loop When Opened With Any `v*` or `l*` Subject.
  - *Raw (1):* `N18-P1-1`.
  - *Loc:* `ui/overlays/PlacesPanelOverlay.tsx:136-152`.
  - *Root Cause & Fix:* `selectedProvId` is included in the `useEffect` dependency array that syncs from `subject`, so any user change to `selectedProvId` immediately triggers the effect and snaps back to `subject`. Track `lastSyncedSubjectRef` and depend ONLY on `[subject]` (not `selectedProvId`).

- **`RC508-P1-09` [`8A`]** — `PlacesPanelOverlay` Exports `zLayer: "modal"` Instead of `"places"` + Unlinked Residents & Duplicate Fetch.
  - *Raw (4):* `N18-P1-2`, `N17-P2-02`, `X04-P1-04`, `H18-P2-5`.
  - *Loc:* `ui/overlays/PlacesPanelOverlay.tsx:52,160-330`, `ui/shell/overlay_registry.ts`.
  - *Root Cause & Fix:* `zLayer: "modal"` breaks `EscRouter` priority (`places` must close before modals/panels, and `P` must not close `places_panel` behind covering modals or locked full screens), breaks `F1` Wiki, and blocks mouse Back/Forward. Additionally, residents render as plain text instead of `<EntityLink>` and place detail triggers a duplicate fetch on mount. Change `zLayer` to `"places"`, guard `P` hotkey against higher-z overlays/locks, link residents via `<EntityLink targetKind="character" />`, and deduplicate the place query.

- **`RC508-P1-10` [`8A`]** — Canonical Storyteller Preset ID Mismatch Drops 3 of 4 Rust Presets (`standard`, `peaceful_dao`, `cataclysmic_chaos`) Across Title, Observer Journal & God Mode.
  - *Raw (6):* `N18-P1-3`, `H18-P1-1`, `H18-P1-2`, `N20-P1-01`, `N20-P1-02`, `X04-P1-03`.
  - *Loc:* `ui/overlays/TitleNewGameModal.tsx:113-166`, `ui/overlays/ObserverJournalOverlay.tsx:49-57,229`, `ui/overlays/god_mode_catalog.ts:53-61`.
  - *Root Cause & Fix:* All three files use legacy preset IDs instead of Rust's canonical 4 presets (`standard`, `peaceful_dao`, `chaotic_realm`, `cataclysmic_chaos`), causing `TitleNewGameModal` to drop host presets & lock out `cataclysmic_chaos`, and breaking active-preset highlighting & creating duplicate options in `ObserverJournalOverlay` / `GodModeDrawer`. Create a single shared `STORYTELLER_PRESETS` SSOT using canonical Rust IDs with EN/VI/ZH labels and consume it in all three overlays.

- **`RC508-P1-11` [`8A`]** — `TitleNewGameModal` Dismissable Into Sessionless Blank Map When `!has_active_world`, Unguarded on `busy`, Keeps Mortal Fields in Observer Mode & Mis-Matches Origin Icons.
  - *Raw (2):* `N20-P1-03`, `N18-P2-8` *(+ `TitleNewGameModal` half of `N20-P2-01`)*.
  - *Loc:* `ui/overlays/TitleNewGameModal.tsx:110-140,289-292,317-370`.
  - *Root Cause & Fix:* `btn-title-continue`, close `×`, and `Escape` dismiss `TitleNewGameModal` even when `!has_active_world`; top buttons ignore `busy`; checking `observerStart` keeps mortal Origin/Spirit Root pickers visible; `originIcon` fails to match canonical Rust origin IDs (`tan_tu`, `tong_mon`, `gia_toc`). Hide/disable Continue, Close, and `Escape` when `!has_active_world`; disable all start/load buttons while `busy`; hide mortal Origin/Root section when `observerStart` is checked; map `tan_tu`/`tong_mon`/`gia_toc` explicitly in `originIcon`.

- **`RC508-P1-12` [`8A`]** — `ObserverWorldPulseDock` Overlaps `WindowIconRail` by 27 px at 720p & 1080p, and 720p `ObserverClockBar` Collides With `AlertRow` & `SeasonPauseBanner`.
  - *Raw (3):* `N18-P1-4`, `H17-P1-4`, `N18-P2-1`.
  - *Loc:* `ui/overlays/HudOverlaysMount.tsx:410`, `ui/hud/ObserverHudSuite.tsx`, `ui/shell/WindowIconRail.tsx:86-97`.
  - *Root Cause & Fix:* `ObserverWorldPulseDock` sits at `right: 98, zIndex: 23`, overlapping `WindowIconRail` (`right: 16..125, zIndex: 24`) by 27 px; at 1280×720, `ObserverClockBar` collides vertically with `AlertRow` and `SeasonPauseBanner`. Offset `ObserverWorldPulseDock` to `right: "calc(var(--ttd-rail-width, 118px) + 24px)"` (clearing `WindowIconRail` completely) and stack `ObserverClockBar` / `AlertRow` / `SeasonPauseBanner` in a single non-overlapping top-center/top-left flex flow or responsive CSS offsets at `<= 1366px`.

- **`RC508-P1-13` [`8A` + Handoff Rust `sim-api`]** — `HudOverlaysMount` Misroutes `"l*"` Slugs, Leaves Observer Pulse KPIs & `onRunUntil` Dead, Wrong `sandboxMode`/`eraLabel`/`onStep`/`onResume`, Brittle Helpers.
  - *Raw (4):* `N18-P1-5`, `N18-P2-3`, `X04-P1-12`, `H18-P2-9`.
  - *Loc:* `ui/overlays/HudOverlaysMount.tsx:194-440`, `ui/overlays/hud_overlays_helpers.ts`.
  - *Root Cause & Fix:* (1) Lines `341, 392` route any entity ID with `.startsWith("l")` to `places_panel` instead of `/^l\d+$/`, misrouting sect/character slugs starting with `"l"`. (2) `ObserverWorldPulseDock` omits `onRequestMode` (KPI buttons dead), omits `onRunUntil`, hardcodes `arcs=[]`/`memorials=[]`, passes raw storyteller preset slug as `eraLabel`, derives `sandboxMode` from a brittle heuristic, `onStep` fails to clear `pausePayload`, and `onResume` starts the observer clock in mortal mode. (3) `hud_overlays_helpers.ts` uses brittle English/VI substring matching and omits `zh_CN`. Fix entity routing with strict `/^l\d+$/` / `/^v\d+$/` / `/^s\d+$/` / `/^p\d+$/`, wire `onRequestMode`, `onRunUntil`, localized `eraLabel`, clear `pausePayload` on `onStep`, gate `onResume` on `observerModeActive`, consume live `arcs`/`memorials` from `observer_dashboard` (Rust handoff), and replace string heuristics with structured DTO fields + full EN/VI/ZH copy.

- **`RC508-P1-14` [`8A`]** — `TooltipLayer` CK3 Lock-Progress Ring (`tooltip-lock-ring-*`) Never Renders or Animates.
  - *Raw (1):* `N18-P1-6`.
  - *Loc:* `ui/tooltip/TooltipLayer.tsx`, `ui/tooltip/tooltip_chain.ts:151-159`.
  - *Root Cause & Fix:* `tooltip_chain.ts:151-159` advances hover-lock progress without bumping `version` (or notifying subscribers), so React never re-renders the SVG lock ring while hovering. Emit subscriber updates (or drive an rAF progress hook subscribed to lock start timestamp + delay) so the CK3 lock-progress ring animates smoothly from 0% to 100% until locked.

- **`RC508-P1-15` [`8A`]** — `TooltipLayer` Stacks Nested Child Tooltips 92% Over Their Parent Card & Ignores `TopHudBar` Safe Y (`74px`).
  - *Raw (1):* `N18-P1-7`.
  - *Loc:* `ui/tooltip/TooltipLayer.tsx`. *(Oracle: `tooltip_layer.gd:66-70` `TOP_BAR_SAFE_Y = 74.0`, `CASCADE_STEP_X = 24.0`, `CASCADE_STEP_Y = 28.0`.)*
  - *Root Cause & Fix:* Nested tooltip placement shifts by a tiny offset without checking parent card bounding rects or `TOP_BAR_SAFE_Y = 74`, overlapping 92% of the parent card and clipping under `TopHudBar`. Place child cards adjacent to the parent's right/left edge when viewport width allows, fall back to v1 `CASCADE_STEP_X=24, CASCADE_STEP_Y=28` on narrow viewports (`< 1450px`) so ancestor headers remain clickable, and clamp `top >= 74`.

- **`RC508-P1-16` [`8A` + Handoff `RC5_07`]** — Right-Click Outside an Open `MapContextMenu` Is Swallowed by `HudOverlaysMount` & Re-Emits Stale Payload.
  - *Raw (4):* `N18-P1-8`, `H18-P1-3`, `X01-05`, `N15-P1-1`.
  - *Loc:* `ui/overlays/HudOverlaysMount.tsx:194`, `App.tsx:437`. *(Companion `RC5_07`: `MapContextMenu.tsx`.)*
  - *Root Cause & Fix:* `HudOverlaysMount`'s fullscreen click-away backdrop intercepts `onContextMenu`, preventing the underlying map canvas from picking the newly right-clicked tile/entity, and `App.tsx` replays stale `ctx` state. On backdrop `contextmenu`, close the current menu, hide/bypass the backdrop with `pointerEvents: "none"` for `elementFromPoint`, and re-dispatch/forward the canvas pick coordinates to the map right-click handler (`RC5_07`) so right-clicking a new target immediately opens fresh context.

- **`RC508-P1-17` [`8A`]** — `GodModeDrawer` Inverted `trigger_tribulation` Hint, Misrouted Target/Secondary Pickers (`world`/`forge`/`fate`) & Legacy Presets.
  - *Raw (2):* `N20-P1-14`, `N18-P2-12`.
  - *Loc:* `ui/overlays/GodModeDrawer.tsx`, `ui/overlays/god_mode_catalog.ts`. *(Verified Rust: `god_mode/ops_npc.rs:534-539` rejects embodied player with `cannot_target_embodied_player`.)*
  - *Root Cause & Fix:* `god_mode_catalog.ts` tells users to target the player for `trigger_tribulation` (inverted — Rust explicitly refuses the embodied player); `GodModeDrawer` computes `activeTargetPickerMode` from the first op on each tab instead of the selected op (breaking `world`/`forge`/`fate` target & secondary pickers); storyteller presets use legacy IDs (linked to `RC508-P1-10`). Derive `activeTargetPickerMode` and secondary picker visibility strictly from the currently selected op definition, fix `trigger_tribulation` hint to specify living non-player NPCs (or detach first), and align preset IDs.

---

### Sub-Lane `8B` — 9 Cultivation / Combat / Craft Windows (`RC508-P1-18` .. `RC508-P1-35`)

- **`RC508-P1-18` [`8B`]** — `FightScreen` `ttd:fight-esc` Fails to Exit Ended Fights, Hardcodes Side A as Player, `Space` Restarts Ended Fights (FP-34), Hotkeys Unscoped & `"Spirit Severing"` Label Drift.
  - *Raw (3):* `N19-P1-1`, `H19-P2-01`, `N19-P2-1`.
  - *Loc:* `ui/windows/fight/FightScreen.tsx:405,417-436`, `ui/windows/fight/fight_dashboard_data.ts:29,463-485`.
  - *Root Cause & Fix:* Extract playback/hotkey helper from `FightScreen.tsx` (`599` LOC!) first. (1) `ttd:fight-esc` omits `isEnded`/verdict dismissal, opening `SettingsModal` instead of dismissing verdict / returning to map. (2) Verdict SFX and summary bullets assume Side A is always the player (`isPlayerA` ignored). (3) `Space` restarts ended fights (violating v1 FP-34) and fight hotkeys fire when modals/inputs are open. (4) `fight_dashboard_data.ts:29` uses `"Spirit Severing"` instead of canonical `"Deity Transformation"`. Handle ended-fight Esc (dismiss verdict -> exit fight), branch victory/defeat SFX & bullets on `isPlayerA`, make `Space` a no-op when `isEnded`, guard hotkeys against open dialogs/inputs, and rename realm 4 to `"Deity Transformation"`.

- **`RC508-P1-19` [`8B`]** — `FightScene.setColorblind` Dead Code in `FightScreen` (Never Called on Mount or Settings Change).
  - *Raw (1):* `X01-08`.
  - *Loc:* `ui/windows/fight/FightScreen.tsx:213-217`.
  - *Root Cause & Fix:* `FightScreen` never reads `settingsQuery.data?.colorblind` or invokes `scene.setColorblind(...)`, so colorblind ward dashes never activate and live `SettingsModal` edits never propagate. Query/subscribe to `colorblind` setting (via `useWindowQuery("settings", ...)` / document `data-colorblind` observer) and call `sceneRef.current?.setColorblind(cb)` on init and change.

- **`RC508-P1-20` [`8B`]** — `FightScreen.handleScrub` Wipes `CombatRowTracker` Without Replaying Prior Rows.
  - *Raw (1):* `X01-09`.
  - *Loc:* `ui/windows/fight/FightScreen.tsx:305-318`.
  - *Root Cause & Fix:* Scrubbing resets `CombatRowTracker` to empty without silently fast-forwarding rows `0..targetRow`, corrupting ward-shatter audio, climax pulse, and heal-delta detection. On scrub, reset tracker and run a silent replay pass over rows `0..targetRow` (suppressing SFX emissions during catch-up) so cumulative ward/HP/climax state matches the scrubbed timestamp.

- **`RC508-P1-21` [`8B` + Handoff Rust `sim-api`/`sim-session`]** — `FormationBoard` Prep Talisman Hydration/Filtering Unwired + `foreseen`/`ambush` & `truong_xa` Preset Mismatch.
  - *Raw (3):* `N19-P1-2`, `H19-P1-04`, `N19-P1-3`.
  - *Loc:* `ui/windows/fight/FormationBoard.tsx:22-26,93,111-124,163-164`. *(Companion Rust: `sim-api/src/view_fight.rs` `FormationBoardView`, `sim-api/src/view_craft_abode.rs` `TalismanItemDto`, `sim-session/src/views/fight.rs` & `actions/fight_formation.rs`.)*
  - *Root Cause & Fix:* Extract helper from `FormationBoard.tsx` (`580` LOC) first. `FormationBoard` casts unemitted `use_kind` on `TalismanItemDto` and `offense_talisman`/`defense_talisman` on `FormationBoardView`, hardcodes `locale: "en"`, and mismatches preset/starter diagram fallbacks (`foreseen`/`ambush`, `truong_xa`) with Rust mutation handlers. Consume the real `use_kind` & prep talisman fields once emitted by Rust (falling back cleanly to template metadata from `crafting_talismans.json` when absent), pass active `useWindowLocale()`, and align preset slot IDs & starter diagram defaults with `actions/fight_formation.rs`.

- **`RC508-P1-22` [`8B` + Handoff `RC5_07`]** — `DaoDoScreen` Escape Handler Uses Bubble Phase (Closes Whole Screen Before Sub-Modals) & `dao_events` Capture Keydown Active Over `side_trees`/Modals + Route Hotkey `"t"` Drift.
  - *Raw (3):* `N19-P1-4`, `H19-P2-03`, `X01-10` *(+ `dao_do/route.tsx:11` hotkey half of `N17-P3-01`)*.
  - *Loc:* `ui/windows/dao_do/DaoDoScreen.tsx:186,279`, `ui/windows/dao_do/route.tsx:11`. *(Companion `RC5_07`: `render/dao_do/dao_events.ts`.)*
  - *Root Cause & Fix:* `DaoDoScreen.tsx:186` registers its `Escape` listener in bubble phase, losing to `use_shell_hotkeys.ts` (capture phase) so Esc closes the entire Dao Do screen instead of `seedsOpen`/`benchOpen`. Meanwhile `dao_events` capture-phase keydown runs while `side_trees`/modals are active, and `dao_do/route.tsx:11` declares `hotkey: "t"` instead of canonical `"d"`. Register `DaoDoScreen`'s sub-modal Escape handler with `{ capture: true }` (calling `stopImmediatePropagation()` when closing `seedsOpen`/`benchOpen`), pass an `isInputBlocked` callback (`() => seedsOpen || benchOpen || glimpseModalOpen || tab === "side_trees" || hasModalOpen()`) to `dao_events`, and set `dao_do/route.tsx:11` `hotkey: "d"`.

- **`RC508-P1-23` [`8B` + Handoff Rust `sim-api`/`sim-session`]** — `TalismanArsenalTab` Reads Phantom `template_id`/`active_contexts` & Passes Global Array Index as `slot_index`.
  - *Raw (3):* `N19-P1-5`, `H19-P1-02`, `N19-P2-5`.
  - *Loc:* `ui/windows/talismans/TalismanArsenalTab.tsx:31-34,133-139,234-246,328`. *(Companion Rust: `sim-api` `TalismanItemDto`, `actions/refining_talisman_ops.rs` reserved/unslot/guard/slot_index contract.)*
  - *Root Cause & Fix:* `TalismanItemDto` lacks `template_id` and `active_contexts`, breaking owned talisman icons and per-context utility active indicators; `TalismanArsenalTab` passes the global item list index `idx` as `slot_index` (instead of combat belt slot `0..N`) and exposes no Unslot button when an item is slotted/reserved. Use explicit belt slot index `0..slots.length-1`, wire an Unslot control once Rust exposes unslotting/reserved status, and bind icon & per-context pill state to `template_id` + `active_contexts` (falling back to item-id icon resolution safely).

- **`RC508-P1-24` [`8B` + Handoff Rust `sim-session`]** — `TalismansScreen` Has Zero Step/Continue Control for `seal_phu_bao` + Route Hotkey `"y"` Drift.
  - *Raw (1):* `N19-P1-7` *(+ `talismans/route.tsx:44` hotkey half of `N17-P3-01`)*.
  - *Loc:* `ui/windows/talismans/route.tsx:44,287-345`. *(Companion Rust: ticker/turn_verb auto-advance or explicit `multi_step` command for `sealing_job`.)*
  - *Root Cause & Fix:* Players can start or cancel `seal_phu_bao`, but `talismans/route.tsx` provides no Step/Continue button while the seasonal ticker does not auto-advance `p.sealing_job`. Add a **Step Sealing (1 Season)** button invoking the active multi-job step command whenever `sealing_job` is active (paired with Rust ticker/command verification), and change `talismans/route.tsx:44` `hotkey: "y"` -> `"t"`.

- **`RC508-P1-25` [`8B` + Handoff Rust `sim-api`/`sim-session`]** — `InsectsTab` Allows `keep = 0` Zombie Colonies (Violating v1 `1..pop-1`) & Resets `breed_target` / Hides Swarm Realm.
  - *Raw (2):* `H19-P1-03`, `N19-P2-7`.
  - *Loc:* `ui/windows/beasts/InsectsTab.tsx:139,143,305,349`. *(Companion Rust: `actions/abode_beasts.rs:212-239`, `sim-api` `InsectColonyDto` `breed_target`/`realm_index`.)*
  - *Root Cause & Fix:* `InsectsTab` sets `min={0}` on the cull keep-count input (matching `abode_beasts.rs:214` allowing `0`, creating 0-population zombie colonies instead of v1 `insect_colony_keeper.gd:651` `1..pop-1`), and `InsectColonyDto` omits `breed_target` & `realm_index`, resetting target inputs on reopen and hiding realm/evolve cap. Clamp cull UI to `min={1}` / `max={Math.max(1, pop - 1)}` (disabling Cull when `pop <= 1` and guiding to Disband), and hydrate `breed_target` & `realm_index` from the extended DTO.

- **`RC508-P1-26` [`8B`]** — `RefiningItemsTab` ("Temper & Nurture") Omits `"Nurture"` (`op: "nurture"`) & Leaves `Tier Raise` Enabled at Max Tier.
  - *Raw (1):* `N19-P1-9`.
  - *Loc:* `ui/windows/refining/RefiningItemsTab.tsx:195-225`.
  - *Root Cause & Fix:* Despite the tab title `"Temper & Nurture"`, `RefiningItemsTab` never renders a button dispatching `refine_item { op: "nurture" }` for natal artifacts, and keeps `Tier Raise` enabled when `it.tier >= 4`. Add a **Nurture Natal Artifact** button (visible/enabled for `it.is_natal`) dispatching `op: "nurture"`, and disable `Tier Raise` when at max tier (aligned with Rust 0-vs-1-based `ItemRecord.tier` fix `XCR-P1-03`).

- **`RC508-P1-27` [`8B` + Handoff Rust `sim-api`/`sim-session`]** — Refining Blueprint Learning Unreachable, Grade-4 Tier Mismatch, Non-Craftable Drop-Only Relics Listed, Permanent `!res.ok` Cache & Dead `named_forge` Controls.
  - *Raw (4):* `N19-P1-10`, `H19-P1-07`, `N19-P2-8`, `H19-P2-09`.
  - *Loc:* `ui/windows/refining/RefiningRecipesTab.tsx:283-310`, `ui/windows/refining/RefiningItemsTab.tsx`, `ui/windows/refining/RefiningKilnAndNamedTab.tsx:48-70`, `ui/windows/refining/route.tsx`. *(Companion Rust: `views/craft_abode_workshop.rs:46-52,170-225`, `sim-api` `RefiningItemDto.template_id`, `p.sealing_job` in `build_refining_detail`.)*
  - *Root Cause & Fix:* (1) `RefiningRecipesTab`'s `"Learn"` button can never fire because `craft_abode_workshop.rs:180` skips unknown named blueprints; (2) grade-4 named blueprints have a 3-way tier mismatch (`T5`/`T4`/`T3`) and `RefiningItemDto` omits `template_id`; (3) `RefiningKilnAndNamedTab` fetches all named items including unique/drop-only relics, permanently caches `!res.ok` fetches, exposes dead `selectedBase`/`cleanInscription` inputs on `named_forge`, and `multi_begin` picks an arbitrary talisman instead of a user-selected one. Fix `RefiningKilnAndNamedTab` to filter strictly `!ni.unique && (ni.sources.length === 0 || ni.sources.includes("craft"))`, clear cached promise on `!res.ok`/error, wire `selectedBase`/`cleanInscription` to `refine_item` (or hide when crafting a fixed named blueprint), add explicit talisman selector for `multi_begin`, consume `template_id` & `sealing_job`, and pair with Rust `craft_abode_workshop.rs` fix.

- **`RC508-P1-28` [`8B` + Handoff Rust `sim-session`]** — `Abode` `take_residence` Mislabeled `"Move / Upgrade"`, Silently Orphans Cave Abodes, Controlled Open-Tile Input & Sticky Confirm.
  - *Raw (2):* `N19-P1-11`, `H19-P1-06`.
  - *Loc:* `ui/windows/abode/route.tsx:279-315`. *(Companion Rust: `build_abode_detail_with_data` rented-residence state + `leave_abode` command.)*
  - *Root Cause & Fix:* Extract helper from `abode/route.tsx` (`568` LOC) first. `take_residence` is labeled `"Move / Upgrade"`, fails/orphans an existing cave abode (no `leave_abode` flow), displays rented residences as `"Unclaimed"`, does not reset `confirmTakeResidence` when changing grade/place, and uses a controlled `<input>` (`abode-open-tile-input`). Clarify Rent Residence vs Open/Upgrade Cave Abode with an explicit warning before replacing an existing cave abode, reset `confirmTakeResidence` on any selection change, replace controlled input with `UncontrolledTextInput`, and pair with Rust `leave_abode` / residence DTO fix.

- **`RC508-P1-29` [`8B` + Handoff Rust `sim-api`/`sim-session`]** — `AbodeWorksSection` Reads Missing `level`/`max_level` (Frozen at `Lv. 1`, Formation Capped at 5) & Missing `price_mult`.
  - *Raw (2):* `N19-P1-12`, `H19-P2-06`.
  - *Loc:* `ui/windows/abode/AbodeWorksSection.tsx:114-116`, `ui/windows/abode/route.tsx`. *(Companion Rust: `sim-api` `AbodeWorkDto.level`/`max_level` & `AbodeDetailView.price_mult`.)*
  - *Root Cause & Fix:* `AbodeWorkDto` lacks `level` and `max_level`, causing `AbodeWorksSection` to default every built work to `Lv. 1`, lock Grade-1 abodes out of upgrades, and cap formations at hardcoded `5`. Consume `level`, `max_level`, and `price_mult` from the extended DTO (falling back to `work.built ? 1 : 0` without hardcoding a fake cap of `5` when `max_level` is provided).

- **`RC508-P1-30` [`8B` + Handoff Rust `sim-session`]** — `InventoryDetailPane` Exposes `"Use"` on `dao_an` (`unseal_item`), Which Unconditionally Fails in Rust.
  - *Raw (2):* `N19-P1-14`, `H19-P1-05`.
  - *Loc:* `ui/windows/inventory/InventoryDetailPane.tsx:224-247`, `ui/windows/inventory/inventory_helpers.ts`. *(Companion Rust: implement `unseal_item` target handling or reject cleanly in `sim-session`.)*
  - *Root Cause & Fix:* `InventoryDetailPane` exposes a direct `"Use"` button for `dao_an` treasures sending `unseal_item` without a target item, which Rust unconditionally rejects with `unseal_requires_target`. Gate `dao_an` behind an inline target-item picker (selecting a sealed item from inventory) or disable with an honest tooltip until Rust supports targetless/targeted unsealing.

- **`RC508-P1-31` [`8B`]** — `TribulationScreen` Double-Fires Major Win SFX (Clobbering `"after_the_tribulation_rain"`), Enables `Phá Cảnh Phù` at 0 Owned, Counts Non-Defense Talismans & Leaks `armedAction`.
  - *Raw (2):* `X01-02`, `H19-P2-08`.
  - *Loc:* `ui/windows/tribulation/route.tsx:153-154`, `ui/windows/tribulation/TribulationPrepControls.tsx:80,114`.
  - *Root Cause & Fix:* (1) `tribulation/route.tsx:153-154` calls BOTH `playGameSfx("tribulation_pass")` AND `playGameSfx("breakthrough_success")` back-to-back, clobbering the `"after_the_tribulation_rain"` follow-up stinger and leaving ambience/music stuck in tribulation state. (2) `TribulationPrepControls` enables the `Phá Cảnh Phù` toggle even when `0` are owned, never disarms `armedAction` on `Escape`/`locked`/`pending`, and `ownedDefTalismans` counts non-defense talismans. Fire ONLY `tribulation_pass` for heavenly tribulation survival (and `breakthrough_success` only for minor non-tribulation breakthroughs), disable `Phá Cảnh Phù` when count is `0`, filter `ownedDefTalismans` strictly to defense-use talismans, and disarm `armedAction` on `Escape`, `locked`, or `pending` change.

- **`RC508-P1-32` [`8B` + Handoff Rust `sim-session`]** — `TribulationScreen` Fake Waves for Realms 0–1, Unreachable Boss Portrait / Phase 2 Wrath / `"View Replay"`, & Un-Surfaced `pending_tribulation_reward`.
  - *Raw (2):* `N19-P1-16`, `N19-P1-15` *(+ `tribulation` half of `X04-P2-06`)*.
  - *Loc:* `ui/windows/tribulation/route.tsx`. *(Verified Rust: `views/lifecycle.rs:426,465` hardcodes `boss_id: None`, `replay_fight_id: None`, and falls back to `ket_dan_to_nguyen_anh` for Realms 0–1.)*
  - *Root Cause & Fix:* Hide heavenly tribulation wave/boss UI cleanly when `data.current_realm_index < 2` (showing standard minor-realm breakthrough prep instead of fake waves); wire boss portrait, Phase 2 Wrath toggle/preview, and `"View Replay"` button to live post-trigger `boss_id` and `replay_fight_id` once Rust populates them; surface a prominent pending-reward claim banner whenever `data.pending === true`.

- **`RC508-P1-33` [`8B` + Handoff Rust `sim-api`]** — `CharacterInteractTab` Reads Phantom `CharacterView.co_residing`, Making `"End Co-Residence"` Unreachable After Reopen.
  - *Raw (3):* `N19-P1-17`, `H19-P1-08`, `X04-P1-05` *(Character half; Relationships -> `RC508-P1-42`, Provinces -> `RC508-P1-40`)*.
  - *Loc:* `ui/windows/character/CharacterInteractTab.tsx:52,195`. *(Verified Rust: `CharacterView` lacks `co_residing`.)*
  - *Root Cause & Fix:* `CharacterInteractTab` reads `(data as { co_residing?: boolean }).co_residing` which `sim-api` never emits, so `"End Co-Residence"` resets to `"Invite to Co-Reside"` on panel reopen. Consume `data.co_residing` once added by Rust handoff and allow toggling safely with explicit status feedback if already co-residing.

- **`RC508-P1-34` [`8B`]** — `character/route.tsx` Lacks `possess_npc` Action in Observer Mode.
  - *Raw (1):* `X04-P1-08` *(`8B` half; `set_retreat_wake_prefs` -> `RC508-P2-13` `8A`; Sect `insect_brood`/`demand_tribute` -> `RC508-P0-09` `8C`)*.
  - *Loc:* `ui/windows/character/route.tsx:285-320`.
  - *Root Cause & Fix:* Verified `possess_npc` has `0` callers in `v2/apps/web/src/`. In `character/route.tsx`, when `sim.observerModeActive && !data.is_player && data.alive`, render an armed **"Possess Cultivator"** button dispatching `dispatchWindowCommand({ kind: "possess_npc", person_id: data.person_id })` and refetching session state on success.

- **`RC508-P1-35` [`8B` + Handoff `RC5_07`]** — `NonCombatFxController` Attached to Scroll Containers on 4 `8B` Routes + 7 Redundant `<WindowTooltipPortal />` Mounts Across `8B`.
  - *Raw (1):* `X01-11` *(`8B` 4-route half; `8C` `auction`/`succession` in `RC508-P1-38`/`RC508-P0-08`; `render/fx/**` in `RC5_07`)*.
  - *Loc:* `ui/windows/abode/route.tsx:205,210`, `ui/windows/refining/route.tsx:216,221`, `ui/windows/talismans/route.tsx:180,185`, `ui/windows/tribulation/route.tsx:214,215`, plus redundant `<WindowTooltipPortal />` in `ui/windows/beasts/route.tsx:106`, `ui/windows/character/route.tsx:128`, `ui/windows/inventory/route.tsx:260`.
  - *Root Cause & Fix:* (1) `abode`, `refining`, `talismans`, and `tribulation` attach `fxStageRef` directly onto `overflowY: "auto"` divs, causing non-combat FX overlays to scroll off-screen (`X01-11`). Wrap each screen in an outer `position: relative; height: 100%; overflow: hidden` stage hosting `fxStageRef`, with a child `height: 100%; overflowY: "auto"` scroll container. (2) Remove all 7 redundant `<WindowTooltipPortal />` mounts across `8B` (`ShellWindowHosts.tsx:271` already renders the singleton portal, so local mounts cause duplicate DOM popover IDs per `N18-P2-4`).

---

### Sub-Lane `8C` — 15 World / Econ / Social / Reference Windows + Smoke Scripts (`RC508-P1-36` .. `RC508-P1-46`)

- **`RC508-P1-36` [`8C` + Handoff Rust `sim-api`]** — `Succession` Phantom Rust DTO Fields Break Karma Display/Gating & Heirloom Lock Filtering.
  - *Raw (2):* `N20-P1-04`, `X04-P1-07` *(cross-ref 7-panel DTO handoff)*.
  - *Loc:* `ui/windows/succession/route.tsx:66-70,225-250`, `ui/windows/succession/SuccessionHeirGrid.tsx:27-36`. *(Verified Rust: `SuccessionDetailView` lacks `karma_total`, `can_retire_peacefully`; `HeirCandidateDto` lacks `karma_cost`; `ItemCardDto` lacks `reserved`, `consigned`, `is_phu_bao`, `is_natal`.)*
  - *Root Cause & Fix:* Once Rust emits `karma_total`, `can_retire_peacefully`, `karma_cost`, and `ItemCardDto.{reserved,consigned,is_phu_bao,is_natal}`, drop the `Extended*` duck-casts in favor of typed `@ttd/bridge-types` fields; until populated, display an explicit server-checked note rather than silently hiding Karma costs or listing locked/natal items as transferable heirlooms.

- **`RC508-P1-37` [`8C` + Handoff Rust `sim-api`/`sim-session`]** — `Market` Phantom Fields (`is_local_market`, `shadow_lots`, `cargo_*`, `claim_box_count`), LT-Pool Mislabeled as Unit Stock, Multi-Unit Buy Underquote, Sell Rounding Drift & Black-Market Fence Rate Drift.
  - *Raw (5):* `N20-P1-07`, `H20-P1-05`, `H20-P2-04`, `H20-P2-05`, `H20-P2-06` *(+ Market Shadow Lots half of `X04-P0-07`)*.
  - *Loc:* `ui/windows/market/route.tsx:268-370`, `ui/windows/market/MarketDetailPane.tsx:52-190`, `ui/windows/market/MarketSellTab.tsx:85-86`, `ui/windows/market/MarketShadowDeskTab.tsx`, `ui/windows/market/market_helpers.ts:40-44,195-210`. *(Verified Rust: `MarketView` lacks `is_local_market`, `cargo_weight`, `cargo_capacity`, `claim_box_count`, `has_shadow_desk`, `shadow_fence_mult`, `shadow_lots`; `op_fence_shadow_item` uses `default_fence_buyback_mult`.)*
  - *Root Cause & Fix:* Extract helper from `market/route.tsx` (`574` LOC) first. (1) `MarketDetailPane` caps `maxStock` using `listing.stock` (which is LT pool depth, not unit count!) and quotes linear `priceLt * qty` instead of Formula G's rising curve, underquoting multi-unit buys; clamp bulk qty cleanly and label pool vs unit stock accurately. (2) `isAtMarketHere` fails open (`return true`) while `placeQuery`/`playerMarketQuery` load and labels remote open markets as `"Closed"` (`isOpen = isAtMarketHere && ...`); separate **Market Status** (Open/Closed) from **Remote Read-Only** badge, and fail closed while location resolves. (3) Match `MarketSellTab` rounding to Rust `v_appraised * spread * margin` and align `BLACK_MARKET_HUBS` fence rate display with `economy.json` / Rust `shadow_fence_mult` + real server `cargo_weight`. (4) Consume server `shadow_lots` & `ItemCardDto` lock flags once Rust handoff lands.

- **`RC508-P1-38` [`8C` + Handoff Rust `sim-api`/`sim-session`]** — `Auction` Keystroke-Clamped `<input type="number">`, Claim Box Location Mismatch, Non-Toggling `Watch`, Phantom `leader_name`/`player_entered` & FX Scroll Stage (`X01-11`).
  - *Raw (2):* `N20-P1-08`, `H20-P2-11` *(+ `auction` half of `X01-11`)*.
  - *Loc:* `ui/windows/auction/route.tsx:180-210`, `ui/windows/auction/AuctionLiveStage.tsx:66,246-350`, `ui/windows/auction/AuctionConsignBar.tsx:95-115`. *(Verified Rust: `world_misc.rs:87-96` `watch_auction` only inserts; `AuctionDetailView` lacks `player_entered`; `AuctionLotDto` lacks `leader_name`.)*
  - *Root Cause & Fix:* (1) Replace keystroke-clamping `onChange` on bid/reserve `<input type="number">` with raw draft string + clamp-on-blur/submit (so typing `200` isn't snapped to `defaultBid` on the first keystroke `"2"`). (2) Do not default `playerEntered = true` when absent — rely on explicit `data.player_entered` (Rust handoff) or disable Bid only when `data.player_entered === false` with clear Enter prompt. (3) Update `Watch` button copy/behavior to match server toggle once Rust `watch_auction` toggles (`actions/world_misc.rs:94-96`) and pass `auction_id` / show location requirement if claim-box collection requires being at the auction hall. (4) Move `fxStageRef` in `auction/route.tsx` onto a non-scrolling outer `overflow: hidden` wrapper (`X01-11`).

- **`RC508-P1-39` [`8C` + Handoff Rust `sim-api`/`sim-session`]** — `BarterPanel` Spirit-Stone Boot Is a Fake Client-Only Preview That Unlocks Under-Offered Trades Without Sending Boot on the Wire.
  - *Raw (2):* `H20-P1-03`, `X04-P1-06`.
  - *Loc:* `ui/windows/barter/route.tsx:154-169,340-360,395-415`. *(Companion Rust: add `boot_lt` / `boot_dir` to `Command::BarterCommit` in `sim-api` + `sim-session`, matching v1 `barter_window.gd:62`.)*
  - *Root Cause & Fix:* `barter/route.tsx:157` adds `clampedBoot` into `effectiveGive` to enable `btn-barter-commit`, yet `dispatchWindowCommand({ kind: "barter_commit", partner_id, give_item_ids, take_item_ids })` never transmits `playerBoot`! Until Rust adds `boot_lt`/`boot_dir` to `Command::BarterCommit`, remove `clampedBoot` from `isAcceptable`/`commitBlockedReason` (or hide the fake preview input behind a feature flag until the wire field lands) so the UI never promises Spirit-Stone Boot that is silently dropped on commit.

- **`RC508-P1-40` [`8C` + Handoff Rust `sim-api`]** — `Provinces` Great Project `"Toggle Access"` Hardcodes `open = true`, `ownsProvince` Allows Unclaimed Provinces & Controlled Jump Input.
  - *Raw (4):* `N20-P1-09`, `H20-P1-06`, `H20-P2-08`, `X04-P2-06` *(Provinces half; + `X04-P1-05` Provinces half)*.
  - *Loc:* `ui/windows/provinces/route.tsx:122-127,210-235`, `ui/windows/provinces/ProvinceWorksTab.tsx:246-254`. *(Verified Rust: `world_misc_ops.rs:309-345` supports `flag: false` & `true`, but `ProvinceGreatProjectDto` omits `public_access`.)*
  - *Root Cause & Fix:* (1) `ProvinceWorksTab.tsx:251` hardcodes `onToggleAccess(gp.id, true)`, making it impossible to revoke access; consume `gp.public_access` from Rust handoff (or offer explicit **Open Access** (`true`) / **Restrict Access** (`false`) buttons when state is unknown). (2) `provinces/route.tsx:125` treats `owner_sect_id === null || ""` as player-sect-owned, enabling `Fund Work` on neutral provinces where Rust `abode_beasts.rs` rejects it — require `data.owner_sect_id === playerSectId`. (3) Replace controlled `jumpInput` `<input>` (`route.tsx:210-235`) with `UncontrolledTextInput`.

- **`RC508-P1-41` [`8C` + Handoff Rust `sim-api`]** — `Sect` Branch-Hall Join Permanently Disabled in UI Despite Backend Support (`PlaceDetailView` Missing `hall_of`).
  - *Raw (1):* `H20-P1-04`.
  - *Loc:* `ui/windows/sect/route.tsx:178-190`. *(Verified Rust: `actions/sects.rs:43-46` checks `pl.hall_of`, but `sim-api/src/view_craft_abode.rs` `PlaceDetailView` omits `hall_of`.)*
  - *Root Cause & Fix:* `sect/route.tsx:180` checks `placeQuery.data?.hall_of`, which `PlaceDetailView` never emits, leaving `atBranchHall` permanently `false` and `btn-sect-join` disabled at all branch halls. Consume `PlaceDetailView.hall_of` once emitted by Rust; as an immediate safe fallback, allow Join when `placeQuery.data?.place_kind === "sect_hall"` and `placeQuery.data?.owner_sect_id === data.sect_id`.

- **`RC508-P1-42` [`8C` + Handoff Rust `sim-api`]** — `Relationships` Dead `su_do` `Errand` Button, `Adopt Disciple` Shown on Master/Disciples, Phantom `co_residing` & `debt_lt` Mislabeled as `"Favour"`.
  - *Raw (2):* `N20-P1-11`, `H20-P2-07` *(+ Relationships half of `X04-P1-05`)*.
  - *Loc:* `ui/windows/relationships/TieCard.tsx:86,106-112,179,264-289`. *(Verified Rust: `views/story.rs:451,478-498` emits `category: "master"`, `label: "su_do"` and currency-only `debt_lt`.)*
  - *Root Cause & Fix:* (1) `views/story.rs:451` emits `category: "master"` / `label: "su_do"` for both masters and disciples, so `isDisciple` (`TieCard.tsx:111`) is always `false` (Errand button dead) and `canAdoptDisciple` (`112`) stays `true` for existing masters/disciples (`lblLow` doesn't include `"master"` when label is `"su_do"`). Exclude `catLow === "master" || lblLow.includes("su_do")` from `canAdoptDisciple` and bind `isDisciple` to a dedicated `role`/`is_disciple` field from Rust `TieRowDto` (with `su_do` + lower-realm/role fallback). (2) Label `tie.debt_lt` as currency (`formatLt(tie.debt_lt)` `"Debt"`), and render `"Favour"` ONLY when Rust emits explicit `tie.debt_strength`. (3) Wire `co_residing` once `TieRowDto` emits it.

- **`RC508-P1-43` [`8C` + Handoff Rust `sim-session`]** — `CharacterFinder` `Watched` Filter Drops Low-ID NPCs (`p1`..`p999`) via Substring `limit: 5`, & Stale Cache Across Turns / New Games (`worldKey` Century Bucket).
  - *Raw (2):* `N20-P1-12`, `H20-P3-01`.
  - *Loc:* `ui/windows/character_finder/route.tsx:78-80,175-205`.
  - *Root Cause & Fix:* (1) `watchedOnly` fetches missing watched NPCs via `character_finder { query: pid, limit: 5 }`, where substring match `"p1"` returns `p1000..p1999` sorted by rating DESC and drops `p1`! Query `character_detail { person_id: pid }` (exact O(1) lookup) for missing watched NPCs instead of substring search. (2) `worldKey` uses `province_count:sect_count:Math.floor(year / 100)`, so it never invalidates on turn advance or `new_game` (and spuriously wipes cache every century). Key `character_finder` invalidation on `revision` (updating loaded pages gracefully or refreshing active page without dropping watch state) and drop `Math.floor(year / 100)`.

- **`RC508-P1-44` [`8C` + Handoff Rust `sim-api`]** — `Quests` Phantom DTO Fields Disable `Locate` & Pin Progress Bar at `0%`, and `Ask for Work` Truncates Candidates at Global Top-500 NPCs.
  - *Raw (3):* `N20-P1-13`, `H20-P1-08`, `H20-P2-14` *(+ Quest `Locate` half of `X04-P0-07`)*.
  - *Loc:* `ui/windows/quests/route.tsx:86-105`, `ui/windows/quests/QuestCards.tsx:26-50,90-105,215-230`. *(Verified Rust: `QuestSummaryDto` omits `target_place_id`, `target_province_id`, `progress_pct`.)*
  - *Root Cause & Fix:* (1) `quests/route.tsx:86-105` pulls `character_finder { limit: 500 }` (global top-500 by rating) and filters client-side for `location_id === playerLoc`, missing colocated low-rank NPCs in `Ask for Work`. Fetch colocated residents directly from `place_detail { place_id: playerLoc }` (`residents_sample` + Rust handoff for full local resident list / `location_filter` on `character_finder`). (2) Consume `target_place_id`, `target_province_id`, and `progress_pct` once emitted on `QuestSummaryDto`, and parse numeric stage progress / fallback target hints cleanly so `Locate` & progress bar reflect real quest state.

- **`RC508-P1-45` [`8C` + Handoff Rust `sim-api`]** — `News` `sects`/`cast`/`eras` Tabs Client-Filter Post-Pagination Despite Server Support & Phantom `entity_labels` Drops Unlinked Chips.
  - *Raw (2):* `N20-P1-16`, `H20-P2-10`.
  - *Loc:* `ui/windows/news/news_helpers.ts:19-21`, `ui/windows/news/route.tsx:100-115,165-172`. *(Verified Rust: `views/story.rs:268-270` supports server-side `category` filtering; `NewsRowDto` lacks `entity_labels`.)*
  - *Root Cause & Fix:* Set `queryCategory: "sects"`, `"cast"`, `"eras"` (matching `news_matches_category` in `views/story.rs`) in `NEWS_CATEGORIES` so pagination queries the full filtered feed server-side. Until `NewsRowDto.entity_labels` is emitted by Rust, render unlinked `entity_ids` safely (or resolve names via tooltip/hover) rather than dropping all unlinked entity chips when `entity_labels` is undefined.

- **`RC508-P1-46` [`8C`]** — `smoke_3browser_wasm.mjs` Broken `perk_picker` Selector, Non-Existent `overlay-tribulation` Selector, Swallowed Wait Timeouts & Missing Blocker Error Codes.
  - *Raw (5):* `N20-P1-15`, `H20-P1-01`, `H20-P1-02`, `X04-P1-13`, `H20-P3-07`.
  - *Loc:* `scripts/smoke_3browser_wasm.mjs:100-156`, `scripts/smoke_3browser_helpers.mjs:33`.
  - *Root Cause & Fix:* (1) `overlay-perk_picker` queries `[data-testid^="perk-offer-"]:not([disabled])` (`PerkPickerOverlay` renders `<article data-testid="perk-offer-...">` and an untestid'd Claim `<button>`, so `btn instanceof HTMLButtonElement` is ALWAYS `false` — never clicks!). Update `PerkPickerOverlay` (`8A` `RC508-P3-10`) and query `[data-testid="overlay-perk_picker"] button:not([disabled])` (select offer + click Claim). (2) `overlay-tribulation` does not exist — tribulation mounts at `[data-testid="full-screen-host"][data-fullscreen-kind="tribulation"]` (`[data-testid="window-tribulation"]`). (3) `tryResolveBlockingEventModal` returns `true` even when `waitForFunction(...).catch(() => {})` timed out; return `false` (or throw) when the modal fails to dismiss. (4) Expand `BLOCKER_CODE_RE` in `smoke_3browser_helpers.mjs:33` to include `glimpse_waiting|tribulation_reward_waiting|life_over`.

---

## 4. Verified Web UI Root Causes — P2 (`RC508-P2-01` .. `RC508-P2-41`)

### Sub-Lane `8A` (`RC508-P2-01` .. `RC508-P2-23`)

- **`RC508-P2-01` [`8A`]** — `Escape` Is a No-Op While `FullScreenHost`'s Unsaved-Changes Prompt (`pendingLeaveDecision`) Is Open.
  - *Raw (1):* `N17-P2-01`. *Loc:* `ui/shell/full_screen_host.ts:267-281`.
  - *Fix:* When `state.pendingLeaveDecision !== null`, handle `escape` by cancelling the prompt (`pendingLeaveDecision: null`) instead of ignoring it.

- **`RC508-P2-02` [`8A`]** — Local-State Popovers (`ObserverWatchlistPopover`, `TurnControls` Popover, `WindowIconRail` `"More..."`) Ignore `Escape`.
  - *Raw (2):* `N17-P2-03`, `H17-P2-7`. *Loc:* `ui/hud/use_shell_hotkeys.ts`, `ui/hud/ObserverHudSuite.tsx`, `ui/turn/TurnControls.tsx`, `ui/shell/WindowIconRail.tsx`.
  - *Fix:* Register open popovers with the shell `EscRouter` context (matching v1 `pick_observer_escape_action`) so `Escape` closes the topmost popover before opening `GameMenuOverlay`.

- **`RC508-P2-03` [`8A`]** — Stepping Back/Forward in `WindowHost` Away From `"wiki"` Fails to Dismiss `wikiSuspendedFull`, Later Resurrecting the Full Screen.
  - *Raw (1):* `N17-P2-04`. *Loc:* `ui/shell/ShellWindowHosts.tsx:246-253,305-334`, `ui/shell/shell_nav_effects.ts:300-305`.
  - *Fix:* Whenever `WindowHost` history navigates away from `"wiki"` to another side panel, explicitly dispatch `clear_wiki_suspension` on `FullScreenHost`.

- **`RC508-P2-04` [`8A`]** — Stale `pendingFrontendRef` Survives World Resets, `mergeFrontendPatch` Drops Reverts, `executeSessionCommand` Can Throw, & `WORLD_REPLACE_COMMANDS` Drift (`9` vs `5`).
  - *Raw (2):* `N17-P2-05`, `H17-P2-4`. *Loc:* `ui/hud/use_world_session.ts:177-183,428-434`, `ui/shell/session_ops.ts:25-85`, `client/wasm_worker.ts:116-122`.
  - *Fix:* Clear `pendingFrontendRef` inside `resetWorldCaches()`; keep explicit revert values in `mergeFrontendPatch` instead of stripping keys equal to baseline; wrap `parseWireReply`/`ensureSharedGameDataLoaded` in `try/catch` inside `executeSessionCommand`; export one shared `WORLD_REPLACE_COMMANDS` set used by both `session_ops.ts` and `wasm_worker.ts`.

- **`RC508-P2-05` [`8A` + Handoff Desktop]** — `wasm_worker.ts` `READ_ONLY_COMMANDS` Diverges From Electron `sim-protocol.js` & `ANY_KIND_SLUG_RE` Scans Full Large Payloads.
  - *Raw (1):* `X04-P2-01`. *Loc:* `client/wasm_worker.ts:105-160`. *(Companion Desktop: `v2/apps/desktop/src/main/sim-protocol.js`.)*
  - *Fix:* Align `READ_ONLY_COMMANDS` identically across `wasm_worker.ts` and `sim-protocol.js` (extract shared constant or document exact parity list), and slice the first `512` chars before running `ANY_KIND_SLUG_RE` so 22 MB `import_godot_json` / `load_game_data_files` strings are never regex-scanned end-to-end.

- **`RC508-P2-06` [`8A`]** — Toggling `"Spoiler-safe duels"` Inside `SeasonPauseBanner` Resets Docked State, Active Tab, Overflow & Revealed IDs.
  - *Raw (1):* `N17-P2-06`. *Loc:* `ui/hud/SeasonPauseBanner.tsx:186-192`.
  - *Fix:* Key the reset `useEffect` strictly on `payload.year`/`payload.season` (or payload identity token), NOT on `spoilerSafe` prop changes.

- **`RC508-P2-07` [`8A`]** — `ToastStack` Replays Consecutive Duplicate Toasts Sequentially & Renders Oldest-on-Top.
  - *Raw (1):* `N17-P2-07`. *Loc:* `ui/hud/ToastStack.tsx:122-151`.
  - *Fix:* Deduplicate consecutive identical `(kind, message)` toasts (incrementing a `×N` counter / refreshing TTL instead of queuing duplicates) and render newest-on-top matching v1 `toast_stack.gd`.

- **`RC508-P2-08` [`8A`]** — `AlertRow` Overflow Chips (`+N!`/`+N`) Are Non-Interactive `<span>`s With English-Only Titles, Stranding Overflowed Blocking Alerts.
  - *Raw (1):* `N17-P2-08`. *Loc:* `ui/hud/AlertRow.tsx:199-221`.
  - *Fix:* Convert overflow chips into accessible `<button>` elements with localized EN/VI/ZH labels that open a popover listing all overflowed alerts (especially blocking ones) so none can be stranded.

- **`RC508-P2-09` [`8A`]** — Hotkey-Opened Side Panels Display Hardcoded English Headers in `vi`/`zh_CN` & Open `WindowHost` Headers Go Stale on Live Locale Switch.
  - *Raw (1):* `N17-P2-09`. *Loc:* `ui/hud/use_shell_hotkeys.ts:298,376`, `ui/shell/ShellWindowHosts.tsx:370`, `ui/shell/shell_host_helpers.ts`.
  - *Fix:* Store `titleKey` (or derive title dynamically from `kind` + active `l10n` locale via `resolvePanelTitle(kind, l10n)`) instead of baking English strings at open time.

- **`RC508-P2-10` [`8A` + Handoff Rust `sim-session`]** — `"2x"` Observer Speed in UI Controls Silently Reset to `"1x"` by `host_frontend.rs`.
  - *Raw (1):* `N01-P2-2`. *Loc:* `ui/hud/ObserverHudSuite.tsx:12,83`, `ui/turn/TurnControls.tsx:12-13`, `ui/shell/shell_host_helpers.ts:141`. *(Verified Rust: `host_frontend.rs:190-193` allows only `"1x" | "4x" | "10x"`.)*
  - *Fix:* Align speed steps across `ObserverHudSuite`, `TurnControls`, `shell_host_helpers`, and `host_frontend.rs` (either add `"2x"` to `host_frontend.rs:191` per Rust handoff or remove `"2x"` from UI if v1 canonical is `1x/4x/10x`; recommend adding `"2x"` in Rust to match existing UI + parity tests).

- **`RC508-P2-11` [`8A`]** — `theme/rosewood.css` Colorblind Palette Parity Gap vs v1 `rosewood_theme.gd`.
  - *Raw (1):* `H17-P2-8`. *Loc:* `theme/rosewood.css`. *(Verified Oracle: `rosewood_theme.gd:63-110`.)*
  - *Fix:* Sync `[data-colorblind="true"]` CSS variables in `theme/rosewood.css` to exact v1 Okabe-Ito values for all 11 element hues, rarity paper/bar colors (`--ttd-rarity-0..5`), and semantic good/bad/warn on-paper & on-wood tokens.

- **`RC508-P2-12` [`8A`]** — `GameMenuOverlay` Missing `!hasWorld`/`playthrough_status === "ended"`/`busy` Guards, Missing Cancel on Armed Actions, Write-Failure State Leak & Blank Empty State.
  - *Raw (2):* `N18-P2-2`, `H18-P2-1`. *Loc:* `ui/overlays/GameMenuOverlay.tsx:170-560`.
  - *Fix:* Extract sub-view from `GameMenuOverlay.tsx` (`565` LOC) first. Disable Save and Observer toggle when `!hasWorld || playthrough_status === "ended"`; block backdrop click, Resume, Settings, and Return-to-Title while `busy`; add explicit Cancel button next to armed Overwrite/Delete/Retire; clear `confirmSlotAction` in `finally` when `writeOpfsSlot` fails; render a styled localized empty-slots notice when no saves exist.

- **`RC508-P2-13` [`8A` + Handoff Rust `sim-api`]** — `SettingsModal` & `GameMenuAudioStrip` Unthrottled Slider IPC Flood, Controlled Thumb Snap-Back While `busy`, Missing `disabled={busy}`, Locale-Keyed Audio Remount, `tooltip_close_grace` Min `0.0` vs `0.3`, Blank Empty Filter, Missing Reset Defaults & Missing `set_retreat_wake_prefs` / Locale-Aware Number Formatters.
  - *Raw (4):* `N18-P2-5`, `H18-P2-2`, `N01-P3-2`, `N18-P3-5` *(+ `set_retreat_wake_prefs` half of `X04-P1-08`)*.
  - *Loc:* `ui/settings/SettingsModal.tsx`, `ui/overlays/GameMenuAudioStrip.tsx`, `ui/components/panel_styles.ts`, `ui/components/ItemCardView.tsx`.
  - *Fix:* Hold local slider draft state while dragging and debounce/commit on `pointerup`/`change` (eliminating IPC flood and thumb snap-back); disable all sliders/audio controls while `busy`; key `GameMenuAudioStrip` sliders by stable bus ID (`master`/`music`/`sfx`/`ambience`/`ui`, covering all 5 buses, not localized `label`); raise `tooltip_close_grace` `min={0.3}` (matching v1 & Rust handoff); add empty-filter notice & **Reset to Defaults** button; add retreat wake-prefs toggle calling `set_retreat_wake_prefs`; replace hardcoded `"en-US"` number formatting in `panel_styles.ts`/`ItemCardView.tsx` with locale-aware formatter.

- **`RC508-P2-14` [`8A`]** — `TooltipLayer` `MutationObserver` Leak/Redundant `onCloseTop()`, Missing `F2` Hotkey, & `WindowTooltipPortal` Missing Locale Subscription.
  - *Raw (3):* `N18-P2-4`, `H18-P2-3`, `H18-P3-3`. *Loc:* `ui/tooltip/TooltipLayer.tsx:251-265`, `ui/components/WindowTooltipPortal.tsx`. *(7 duplicate `WindowTooltipPortal` mounts removed in `8B` `RC508-P1-35`.)*
  - *Fix:* Observe `document.body` (or a stable shell container ref) so drawer mount/unmount is detected even if `[data-testid="window-host-drawer"]` didn't exist when `isOpen` flipped `true`; remove redundant `onCloseTop()` after `chain.closeAll()`; handle `F2` alongside `Q`/`Enter` in word `onKeyDown`; subscribe `WindowTooltipPortal` to `useWindowLocale()` and ensure unique DOM IDs across map vs window tooltip instances.

- **`RC508-P2-15` [`8A`]** — `HistoricalChartCanvas` Unwired in v2, Duplicate Rounded Y-Ticks, Index-Based X-Ticks/Tooltip Flip on Year-Linear Axis, Stale Colorblind Colors, Non-Localized Suffixes & Stale `hiddenIds`.
  - *Raw (4):* `N18-P2-6`, `H18-P2-7`, `N18-P3-2`, `H18-P3-4`. *Loc:* `ui/widgets/HistoricalChartCanvas.tsx` (`564` LOC).
  - *Fix:* Extract formatting/tick helpers first (`<= 520` LOC). Deduplicate rounded Y-ticks; compute X-ticks & tooltip left/right flip from true linear year coordinates (not array index); re-resolve CSS colors when `data-colorblind` changes; localize compact suffixes, year prefix (`Y`/`Năm`/`年`), 5-year bucket caption, and fallback `aria-label`; reset `hiddenIds` when mode/series set changes; document readiness for wiring once `EconomyDetailView`/`WorldLegendsView` expose time-series snapshots.

- **`RC508-P2-16` [`8A`]** — `panel_styles.ts` `rarityColorVar` Ignores `--ttd-rarity-0..5`, Collapsing Earth (3) and Heaven (4) on Parchment & Breaking Dark Contrast.
  - *Raw (1):* `N18-P2-9`. *Loc:* `ui/components/panel_styles.ts:115-120`.
  - *Fix:* Map `rarity 0..5` directly to `var(--ttd-rarity-0)` .. `var(--ttd-rarity-5)` (and paper/dark variants matching `theme/rosewood.css`) so all 6 rarity tiers stay visually distinct with WCAG contrast.

- **`RC508-P2-17` [`8A`]** — `LineageTreeCanvas` Wide Trees Start Subject Off-Screen, Stale `pan`/`zoom` on Character Switch, Missing Portrait `onError`, Wheel Zoom, Keyboard Pan, `+N` Overflow & Node Tooltips.
  - *Raw (2):* `N18-P2-10`, `H18-P2-8`. *Loc:* `ui/widgets/LineageTreeCanvas.tsx`.
  - *Fix:* Center initial pan on the subject node (clamped to bounds), reset `pan`/`zoom` when `nodes` subject changes, attach `onError` fallback on portrait `<img>`, add wheel zoom + arrow-key pan, cap crowded sibling rows with `+N` overflow badge, and emit hover tooltips via `hoverWindowTooltip`.

- **`RC508-P2-18` [`8A`]** — `window_runtime.ts` `useWindowQuery` Returns Stale Previous-World Data Across `resetWindowRuntimeState()`, Omits `view` From Deps, & Unbounded `tooltipCache` Without In-Flight Dedup.
  - *Raw (1):* `N18-P2-11`. *Loc:* `ui/components/window_runtime.ts:432-458` (`559` LOC).
  - *Fix:* Bump a `worldResetEpoch` inside `resetWindowRuntimeState()` and immediately discard/clear `useWindowQuery` state when epoch advances; include serialized `view` key in `useEffect` deps; cap `tooltipCache` with LRU bound (`<= 256` entries) and deduplicate concurrent in-flight tooltip fetches.

- **`RC508-P2-19` [`8A`]** — `BreakdownTable` Hardcodes `"en-US"` Number Formatting.
  - *Raw (1):* `H18-P2-10`. *Loc:* `ui/tooltip/BreakdownTable.tsx`.
  - *Fix:* Format numbers using the active locale (`vi-VN`, `zh-CN`, `en-US`) derived from `l10n.getLocale()`.

- **`RC508-P2-20` [`8A` + Handoff Rust `sim-api`]** — `ObserverJournalOverlay` Debounce Lags Submit Buttons, Inputs Never Clear & Missing v1's 10 Thiên Đạo Journal Milestones.
  - *Raw (1):* `N20-P2-04`. *Loc:* `ui/overlays/ObserverJournalOverlay.tsx`.
  - *Fix:* Read live input ref value on submit (no debounce lag), clear inputs after successful note/bookmark submit, and render v1's 10 Thiên Đạo Journal milestones when exposed on `ObserverDashboardView` (Rust handoff).

- **`RC508-P2-21` [`8A`]** — `GodModeDrawer` Op/Seed Buttons Stay Enabled When Sandbox Is Off & `story_seed_catalog` Is Untranslated.
  - *Raw (1):* `N20-P2-08`. *Loc:* `ui/overlays/GodModeDrawer.tsx`, `ui/overlays/god_mode_catalog.ts`.
  - *Fix:* Disable all mutating op & seed buttons when `!data.sandbox_enabled` (showing an inline notice to enable Sandbox first), and localize `story_seed_catalog` titles/descriptions in EN/VI/ZH.

- **`RC508-P2-22` [`8A` + Handoff `RC5_07`]** — Unwired `slider_tick` on Settings/Menu Audio Sliders, Missing 4 `winter_peaks` Ambience Triggers in `TopHudBar`, & Unwired Gameplay SFX Callers.
  - *Raw (1):* `X01-16`. *Loc:* `ui/hud/TopHudBar.tsx`, `ui/settings/SettingsModal.tsx`, `ui/overlays/GameMenuAudioStrip.tsx`. *(Companion `RC5_07`: `audio/ui_cues.ts` / `audio/ambience_director.ts`.)*
  - *Fix:* Emit throttled `playUiCue("slider_tick")` on `SettingsModal` and `GameMenuAudioStrip` slider step changes; pass `season`/`terrain` (winter + mountain/peak) context from `TopHudBar` / `use_shell_media` so `winter_peaks` ambience triggers; wire remaining shipped SFX cues at their respective UI action acks.

- **`RC508-P2-23` [`8A`]** — `en_PSEUDO` Clamped to `"en"`, `zh_CN` Missing Inline Fallback & Hardcoded English Strings/Accessibility Gaps Across `8A` Shell/HUD/Overlays.
  - *Raw (6):* `X04-P2-03`, `N18-P3-4`, `H17-P3-1`, `N17-P3-02`, `H18-P3-7`, `N20-P3-02`.
  - *Loc:* `ui/components/window_runtime.ts`, `ui/settings/SettingsModal.tsx`, `ui/overlays/{HudOverlaysMount,GameMenuOverlay,ObserverJournalOverlay,PlacesPanelOverlay,TitleNewGameModal,GodModeDrawer}.tsx`, `ui/shell/{shell_host_helpers.ts,WindowIconRail.tsx}`, `ui/hud/{ObserverHudSuite,ProvinceLedgerPanel,TopHudBar,PlayerPortraitDock}.tsx`, `App.tsx`.
  - *Fix:* Preserve `PSEUDO_LOCALE` (`"en_PSEUDO"`) through `useWindowLocale()`, `SettingsModal`, `HudOverlaysMount`, `resolveFullScreenTitle()` (use `l10n.t(...)` instead of `l10n.getCatalog("en_PSEUDO")`), and all HUD/shell helpers; fix `label()`/`tLabel()` helpers so `zh_CN` falls back to inline `zh` (via `trUiText`) when `zh_CN.po` lacks the key instead of returning English from `en.po` fallback; pass explicit 3rd `zh` arg on all `uiText` calls and localize remaining hardcoded English strings in `ProvinceLedgerPanel`, `ObserverHudSuite`, `TopHudBar`, and `App.tsx`.

---

### Sub-Lane `8B` (`RC508-P2-24` .. `RC508-P2-33`)

- **`RC508-P2-24` [`8B`]** — `portrait_resolver.ts` Hardcoded `age < 90` Aging, 476 Aged Cast Variants Ignored, Missing Same-Sex Fallback Tiers, Permanent Negative Manifest/Ladder Caches & Unreset `failedUrl`.
  - *Raw (2):* `N18-P2-7`, `N19-P3-2`. *Loc:* `ui/windows/character/CharacterPortraitFrame.tsx:24`, `ui/windows/character/portrait_resolver.ts:95-147`, `ui/windows/character/character_helpers.ts:104-129`.
  - *Fix:* Compute age-bracket ratio from `age / lifespan_max` (not hardcoded `90`), index `__p1`/`__p2` aged cast variants from the portrait manifest, implement same-sex fallback tiers before cross-sex/silhouette, clear `manifestPromise` and `realmSpecsPromise` (`character_helpers.ts:104-129`) on `!res.ok`/network error so transient failures retry, and reset `failedUrl` in `CharacterPortraitFrame.tsx` via `useEffect` on `data.person_id` / `portraitUrl`.

- **`RC508-P2-25` [`8B`]** — `DaoDoScreen` Audio Cues Diverge From v1 Oracle, Shadowed `newlyUnlocked` Branch, Fragile `way_glimpse` String Regex, `"am"` Fallback & Duplicate `named_forge` Listing.
  - *Raw (3):* `N19-P2-2`, `H19-P2-05`, `H19-P3-04`. *Loc:* `ui/windows/dao_do/DaoDoScreen.tsx:373-412`, `ui/windows/refining/route.tsx:164`.
  - *Fix:* Reorder audio cue dispatch in `DaoDoScreen.runCommand` so `newlyUnlocked` fires guqin unlock ONLY on first Way unlock (normal node allocation fires `dao_node_allocate`), avoid regex-parsing localized `way_glimpse` text (read structured `way_id` / `state.glimpse_offers`), remove hardcoded `"am"` fallback when Way catalog is empty, and exclude `category === "named_forge"` from the `Forge` tab in `refining/route.tsx:164` so named blueprints appear solely in `Named Forge`.

- **`RC508-P2-26` [`8B` + Handoff Rust `sim-api`/`sim-session`]** — `fetchWayGraph` Ignores NPC `person_id` Subject.
  - *Raw (1):* `N19-P2-3`. *Loc:* `ui/windows/dao_do/dao_data_client.ts:356`, `ui/windows/dao_do/DaoDoScreen.tsx`. *(Companion Rust: add `person_id` to `ViewReq::DaoWayGraph` & `build_dao_way_graph`.)*
  - *Fix:* Thread `subjectPersonId` through `fetchWayGraph(client, wayId, personId)` so inspecting an NPC's Dao Way displays the NPC's allocated Way nodes instead of the player's.

- **`RC508-P2-27` [`8B` + Handoff Rust `sim-api`]** — `SideTreePanel` Missing `free_remaining`/`free_available` & `DaoDoScreen` Benchmark Fights the Same NPC 24×.
  - *Raw (1):* `N19-P2-4`. *Loc:* `ui/windows/dao_do/SideTreePanel.tsx:359`, `ui/windows/dao_do/DaoDoScreen.tsx:484`.
  - *Fix:* Consume `free_remaining`/`free_available` on `DaoSideTreeDto` once emitted by Rust, and pass diverse benchmark opponent IDs (sampled across realms/archetypes from `character_finder` / `rankings`, or `null` for server pool) instead of `[]` which fights the same NPC 24 times.

- **`RC508-P2-28` [`8B`]** — `DaoDoToolbar` Lists All 11 Start Nodes Without Root Filter, Skips Confirm-in-Place & Lacks Tab Tooltips.
  - *Raw (1):* `H19-P2-02`. *Loc:* `ui/windows/dao_do/DaoDoToolbar.tsx`.
  - *Fix:* Filter or mark eligible start nodes according to the character's spirit roots, require 2-step confirm-in-place before committing irreversible start-node choice, and add localized tooltips to toolbar tabs.

- **`RC508-P2-29` [`8B`]** — `WayGlimpseModal` & `WayPanel` Execute Irreversible Unlock & Decline in 1 Click and Fall Back to Hardcoded `startId = 0`.
  - *Raw (1):* `H19-P2-04`. *Loc:* `ui/windows/dao_do/WayGlimpseModal.tsx:310-440`, `ui/windows/dao_do/WayPanel.tsx:100-135`.
  - *Fix:* Add 2-step arm-then-confirm on **Confirm Unlock** and **Decline Glimpse**, and resolve the Way's real `start_id` (fetching `dao_way_graph` before confirming if not loaded) instead of passing `0`.

- **`RC508-P2-30` [`8B` + Handoff Rust `sim-session`]** — `BeastsTab` Raw Snake-Case Species & Unconfirmed `bind_natal_beast` Displacement + `InsectsTab` Over-Included Non-Core Feed Items.
  - *Raw (2):* `N19-P2-6`, `H19-P2-07`. *Loc:* `ui/windows/beasts/BeastsTab.tsx:231,277,293`, `ui/windows/beasts/InsectsTab.tsx`. *(Companion Rust: `build_beasts_detail` & `collect_sheet_env_beasts` honoring `PersonRecord.family_id`.)*
  - *Fix:* Format `beast.species` via localized species lookup/humanizer (no raw snake_case), add a 2-step warning confirmation when `bind_natal_beast` will displace an already-bound natal beast, and pair with Rust `family_id` + `feed_item_ids` (`XCR-P1-02`) fixes.

- **`RC508-P2-31` [`8B`]** — `InventoryEquipmentStrip` Bypasses `locked` Guard on Non-Selected Slots & `MANUAL_KINDS` / `consumable` `"Use"` Disagree With Rust.
  - *Raw (1):* `N19-P2-9`. *Loc:* `ui/windows/inventory/route.tsx:215,398`, `ui/windows/inventory/InventoryEquipmentStrip.tsx:181`, `ui/windows/inventory/inventory_helpers.ts:132-142`.
  - *Fix:* Pass `locked` (not only `busyItemId`) into `InventoryEquipmentStrip` buttons so non-selected slots cannot unequip while locked; align `MANUAL_KINDS` with Rust (add `artifact_blueprint`, remove `formation_diagram`/`scripture` unless handled by Rust); hide/disable `"Use"` on unsupported `consumable` kinds.

- **`RC508-P2-32` [`8B` + Handoff Rust `sim-api`]** — Phantom `CharacterTieSummaryDto` (`age`/`realm_index`/`alive`/`sex`) & Unbacked `Ext` Casts (`is_phu_bao`, `free_remaining`, Stale `FormationBoard` Link Comment).
  - *Raw (2):* `N19-P2-11`, `H19-P3-02`. *Loc:* `ui/windows/character/CharacterTabs.tsx:414-444`, `ui/windows/inventory/inventory_helpers.ts:129,181`, `ui/windows/dao_do/SideTreePanel.tsx:359`, `ui/windows/fight/FormationBoard.tsx:281`.
  - *Fix:* Replace synthetic fallbacks in `CharacterTabs`'s `LineageTreeCanvas` adapter once `CharacterTieSummaryDto` emits `age`/`realm_index`/`alive`/`sex`, consume typed `ItemCardDto.is_phu_bao` & `DaoSideTreeDto.free_remaining`, and fix the stale `FormationBoard.tsx:281` comment.

- **`RC508-P2-33` [`8B`]** — `CharacterOverviewTab` `dan_doc` Subtitle Mislabels Cultivation Penalty in VI/ZH, Ignores `dan_doc_no_penalty` & `character_helpers.ts` Uses `"Spirit Severing"`.
  - *Raw (1):* `N19-P2-12`. *Loc:* `ui/windows/character/CharacterOverviewTab.tsx:151-158`, `ui/windows/character/character_helpers.ts:182`.
  - *Fix:* Correct VI/ZH `dan_doc` subtitle to describe cultivation-speed penalty (`dan_doc / 200`), show `"Exempt (dan_doc_no_penalty)"` when the immunity trait/effect is active, and update `character_helpers.ts:182` `"Spirit Severing"` -> `"Deity Transformation"`.

---

### Sub-Lane `8C` (`RC508-P2-34` .. `RC508-P2-41`)

- **`RC508-P2-34` [`8C`]** — `Codex` Origin Banner Matcher Misses Real Origin IDs (`tan_tu`/`tong_mon`/`gia_toc`), 5 of 10 Books Fall Back to Generic Icon & `CodexPanel` Ignores `props.section`/`props.subject`.
  - *Raw (2):* `N20-P2-01` *(Codex half; Title half in `RC508-P1-11`)*, `N20-P2-02`. *Loc:* `ui/windows/codex/codex_helpers.ts:20-62`, `ui/windows/codex/route.tsx:47-60`.
  - *Fix:* Map `tan_tu`/`tong_mon`/`gia_toc` in `resolveOriginBanner`, add explicit icon mappings for all 10 canonical codex books in `resolveCodexBookIcon`, and honor `section`/`subject` props on `CodexPanel` mount/change to select the target tab/book/entry.

- **`RC508-P2-35` [`8C`]** — `Wiki` `F1` Capture Guard Matches Non-Modal `places_panel` Overlay.
  - *Raw (1):* `N20-P2-03`. *Loc:* `ui/windows/wiki/route.tsx:83-89`.
  - *Fix:* Narrow `document.querySelector(...)` from `[data-testid^="overlay-"]` to blocking modal testids (`overlay-event_modal`, `overlay-perk_picker`, `overlay-game_menu`, `overlay-title_new_game`) so `F1` still closes Wiki while non-modal `places_panel` is mounted.

- **`RC508-P2-36` [`8C`]** — `Sect` Redundant 7+ Great-Sect Fan-Out Refetch on Every `revision` Tick & Over-Permissive Rank Checks (`pho_tong_chu`/`dai_truong_lao`).
  - *Raw (2):* `N20-P2-05`, `H20-P2-01`. *Loc:* `ui/windows/sect/route.tsx:125-150`, `ui/windows/sect/sect_helpers.ts:351-385`. *(Verified Rust: `actions/sects.rs:232` checks `truong_lao | tong_chu`.)*
  - *Fix:* Hydrate Great Sect summaries lazily only when the `great` tab is active (or from `world_legends.great_powers` directly) instead of issuing 7+ `sect_detail` RPCs on every `revision` tick; align `isSectDiplomacyRank` strictly with `actions/sects.rs:232` (`tong_chu`/`truong_lao`) and `isSectLeadRank` with `world_misc_sect.rs:286`.

- **`RC508-P2-37` [`8C` + Handoff Rust `sim-api`]** — `Rankings` `sectSummary` & `sects`/`talents` Re-Sorts Operate Only on Current 500-Row Page & 3 Tabs Permanently Unbacked.
  - *Raw (2):* `N20-P2-06`, `H20-P2-09`. *Loc:* `ui/windows/rankings/route.tsx:117-149`.
  - *Fix:* Add an explicit `"Page sample (N / total)"` caveat when re-sorting `sects`/`talents` or computing `sectSummary` on `data.total > PAGE_LIMIT` until Rust `ViewReq::Rankings` adds `sort_by` / dedicated wealth/renown/beasts ladders.

- **`RC508-P2-38` [`8C` + Handoff Rust `sim-api`]** — `WorldLegends` Phantom `wars`/`relics`/`legends_total`/`fallen_legends_total` Fields Leave Tabs Empty/Sampled.
  - *Raw (2):* `N20-P2-07`, `H20-P2-13`. *Loc:* `ui/windows/world_legends/WorldLegendsTabs.tsx`, `ui/windows/world_legends/route.tsx`.
  - *Fix:* Replace duck-typed `ExtendedWorldLegendsView` casts with typed `@ttd/bridge-types` fields once Rust `WorldLegendsView` emits `wars`, `relics`, `legends_total`, and `fallen_legends_total`.

- **`RC508-P2-39` [`8C` + Handoff Rust `sim-api`/`sim-session`]** — `Economy` Capped 30 Spreads & Missing `sect_treasuries`/`wonders` + Remaining Phantom DTO Fields Across `8C`.
  - *Raw (2):* `H20-P2-12`, `X04-P2-04`. *Loc:* `ui/windows/economy/EconomySubTabs.tsx`, `ui/windows/economy/route.tsx`. *(Verified Rust: `craft_abode_extra.rs:144` caps spreads at `.take(30)`.)*
  - *Fix:* Display `spreads.length` vs `data.market_count` honestly when truncated and consume typed `sect_treasuries` & un-capped spreads once Rust handoff lands.

- **`RC508-P2-40` [`8C` + Handoff Rust `sim-api`]** — `Quests` Displays Raw `board_id` & Hardcodes `4` Seasons/Year.
  - *Raw (1):* `N20-P2-09`. *Loc:* `ui/windows/quests/QuestCards.tsx:62-66,274`.
  - *Fix:* Consume `offer.board_name` once emitted by Rust (and humanize/resolve known `l*`/`s*` IDs cleanly as fallback instead of displaying raw `l42:board`), and import the shared `SEASONS_PER_YEAR` constant instead of hardcoding `4`.

- **`RC508-P2-41` [`8C` + Handoff Rust `sim-api`]** — `Rankings`, `Relationships` & `WorldLegends` Synthesize Portrait Ages Due to Missing `age`/`target_age` DTO Fields.
  - *Raw (1):* `N20-P2-10`. *Loc:* `ui/windows/rankings/route.tsx:157`, `ui/windows/relationships/TieCard.tsx:100`, `ui/windows/world_legends/WorldLegendsTabs.tsx:252`.
  - *Fix:* Consume typed `age` / `target_age` fields once emitted by Rust `sim-api` (falling back to neutral portrait bracket without mutating synthetic age numbers).

---

## 5. Verified Web UI Root Causes — P3 (`RC508-P3-01` .. `RC508-P3-23`)

### Sub-Lane `8A` (`RC508-P3-01` .. `RC508-P3-13`)
- **`RC508-P3-01` [`8A`]** *(Raw: `N17-P3-01`, `H17-P3-3`, `H18-P3-1`)* — `ui/shell/shell_host_helpers.ts:95,112`, `ui/hud/use_shell_hotkeys.ts`, `ui/overlays/GameMenuOverlay.tsx:95,506-518`: Remove duplicate `y` alias for `talismans`, align Observer hotkey/Z2 hidden kinds (`OBSERVER_Z2_HIDDEN_KINDS`), align `HOTKEY_ROWS` 1:1 with labels, and add third-party font/library license notices in Credits.
- **`RC508-P3-02` [`8A`]** *(Raw: `N17-P3-04`)* — `ui/shell/ShellWindowHosts.tsx`, `ui/hud/use_shell_hotkeys.ts`: Switch mouse Back/Forward (`XBUTTON1`/`XBUTTON2`) from `mouseup` to `mousedown`/`pointerdown`, guard on `!lensMenuOpen`, and skip navigation SFX when history step is unavailable.
- **`RC508-P3-03` [`8A`]** *(Raw: `N17-P3-05`)* — `App.tsx`, `ui/outliner/OutlinerPanel.tsx`: Guard Outliner pin hover so it does not reposition `tooltipAnchor` while a map tooltip is locked.
- **`RC508-P3-04` [`8A`]** *(Raw: `N17-P3-06`)* — `ui/shell/WindowIconRail.tsx`: Forward `disabled` prop to `"More..."` drawer items and close the drawer when any hotkey opens a full screen.
- **`RC508-P3-05` [`8A`]** *(Raw: `H17-P3-4`)* — `theme/rosewood.css:163`, `theme/rosewood_kit.css:235`, `ui/shell/WindowIconRail.tsx:266,334`: Raise sub-`11px` font tokens (`--ttd-text-xs: 10px`, `.ttd-rail-hotkey`) to `>= 11px` floor.
- **`RC508-P3-06` [`8A`]** *(Raw: `H17-P3-5`)* — `ui/hud/use_world_session.ts`, `ui/shell/shared_session.ts`: Replace fragile error-string matching with structured `errorCode`, preserve queued command messages on rapid dispatch, and add a timeout/abort bound on `waitForSharedClient()`.
- **`RC508-P3-07` [`8A`]** *(Raw: `H17-P3-6`)* — `theme/rosewood.css`, `theme/rosewood_kit.css`: Add `@media (prefers-reduced-motion: reduce)` CSS fallback disabling transitions/animations.
- **`RC508-P3-08` [`8A`]** *(Raw: `H17-P3-7`)* — `l10n/po_parser.ts`, `theme/rosewood_kit.css`, `client/wasm_worker.ts`: Minor hygiene — handle escaped multiline `.po` edge cases cleanly, replace literal `rgba()` in `rosewood_kit.css` with theme tokens, and cap `wasm_worker.ts` payload tail-scan.
- **`RC508-P3-09` [`8A`]** *(Raw: `N18-P3-1`)* — `ui/tooltip/TooltipLayer.tsx`: Extend `RAW_ENTITY_ID_RE` to catch `mk:*` (`mk:s1` / `mk s1`) loading titles, render `" ↗"` wiki indicator at depth 5, and skip self-term links (`target === currentKey`).
- **`RC508-P3-10` [`8A`]** *(Raw: `N18-P3-3`)* — `ui/overlays/PerkPickerOverlay.tsx`: Make perk cards keyboard-accessible (`<button>` or `role="radio"` with `tabIndex={0}` & `Enter`/`Space` handling) and add `data-testid="btn-perk-claim"` to the Claim button (paired with `RC508-P1-46`).
- **`RC508-P3-11` [`8A` + Handoff `RC5_07`]** *(Raw: `N18-P3-6`)* — `ui/overlays/CompanionMaterialPicker.tsx`: Reset `foldedSearch` and `lastPicked` whenever the picker opens with a new payload. *(MapContextMenu close-after-action half routed to `RC5_07`.)*
- **`RC508-P3-12` [`8A`]** *(Raw: `H18-P3-2`)* — `ui/overlays/ObserverJournalOverlay.tsx:183`, `ui/overlays/PlacesPanelOverlay.tsx:296`: Localize close button `aria-label="Close"` via `uiText(lang, "Close", "Đóng", "关闭")`.
- **`RC508-P3-13` [`8A`]** *(Raw: `N20-P3-03`)* — `ui/overlays/GodModeDrawer.tsx`, `ui/overlays/god_mode_catalog.ts`: Remove duplicate bare `"set_relation"` quick token and group the `world` tab Quick Token `<select>` with `<optgroup>`.

### Sub-Lane `8B` (`RC508-P3-14` .. `RC508-P3-17`)
- **`RC508-P3-14` [`8B`]** *(Raw: `N19-P3-1`)* — `ui/windows/fight/FormationBoard.tsx:281`: Render mutual directional `feed` pairs as dual curved/offset directed arrows rather than misclassifying them as undirected `adj` dashed lines.
- **`RC508-P3-15` [`8B`]** *(Raw: `H19-P3-01`)* — `ui/windows/fight/fight_playback_helpers.ts:29-50`: Delete dead diverging duplicate `isTribulationPlayback` and re-export SSOT from `render/fight/vfx_timeline.ts:217`.
- **`RC508-P3-16` [`8B`]** *(Raw: `H19-P3-03`)* — `ui/windows/fight/FormationBoard.tsx:571`: Add `disabled={isDisabled}` to `btn-formation-test-duel` ("Test in Practice Duel").
- **`RC508-P3-17` [`8B`]** *(Raw: `X01-19` `8B` half)* — `ui/windows/fight/FightScreen.tsx:183,194`: Pause the 60 FPS `WebGLHost` render loop while the opaque Formation tab is active, resuming when returning to the Arena tab.

### Sub-Lane `8C` (`RC508-P3-18` .. `RC508-P3-23`)
- **`RC508-P3-18` [`8C`]** *(Raw: `N20-P3-01`, `H20-P3-06`)* — `ui/windows/codex/CodexTabs.tsx:125`, `ui/windows/codex/route.tsx:64,219`: Replace raw Unicode dingbat `◇` for locked achievements with `/assets/icons/ui/badge_lock_brass.png`; restrict `"Undiscovered Secret"` masking strictly to `book === "secrets"` (matching v1 `codex.gd:287`), keeping non-secret catalog books searchable.
- **`RC508-P3-19` [`8C`]** *(Raw: `N20-P3-04`)* — `scripts/smoke_3browser_helpers.mjs:79-92,299`: Sort `.targets/slot-*` by mtime descending (not lexicographic slot name) when selecting `sim-cli`, and assert `initial.livingCount >= 5000` (or compare against `y200_prestate.json` dynamically) instead of hardcoding `!== 5112`.
- **`RC508-P3-20` [`8C`]** *(Raw: `H20-P3-02`)* — `ui/windows/succession/route.tsx`: Disarm `armedAction` whenever `selectedHeirId` changes and show the selected heir's name on `btn-succession-confirm-succeed`.
- **`RC508-P3-21` [`8C`]** *(Raw: `H20-P3-03`)* — `ui/windows/succession/route.tsx:174`, `ui/windows/market/route.tsx:176`, `ui/windows/auction/route.tsx:148`: Surface a warning notice instead of silently swallowing pagination errors with `.catch(() => [])` when fetching inventory pages past 500 items.
- **`RC508-P3-22` [`8C`]** *(Raw: `H20-P3-04`)* — `ui/windows/wiki/route.tsx:157`: Increase `deepLinkExactQuery` limit (or add an exact-slug `slug` field on `ViewReq::WikiIndex`) so short leaves matching `> 50` entries do not miss the exact target article.
- **`RC508-P3-23` [`8C`]** *(Raw: `H20-P3-05`)* — `ui/windows/barter/route.tsx:178`: Account for `clampedBoot` (once wired) and NPC appraisal multiplier note in `autoBalance`.

---

## 6. Cross-Crate Handoffs

### 6.1 Cross-Crate-Only Root Causes (`XCR-*`, 13 Verified Root Causes Outside `RC5_08` Files)

| ID | Sev | Target Owner | Raw Sources | Verified Location & Concrete Fix Spec |
|---|---|---|---|---|
| **`XCR-P0-01`** | **P0** | Rust `sim-session` | `N20-P0-01`, `H20-P1-07` | `v2/crates/sim-session/src/views/story.rs:104`: Filters `if status != "active" { return false; }`, whereas `sim-story/src/quests/service.rs:173,294` writes `"accepted"`, `"completed"`, `"abandoned"`, `"expired"` (`is_active_status` at `:706`). Include all player-owned non-`"offered"` quests (`accepted`, `active`, `open`, `orphaned`, `completed`, `failed`, `expired`, `abandoned`) so active, completed, and failed tabs populate. |
| **`XCR-P0-02`** | **P0** | Rust `sim-session` | `N19-P0-2` | `v2/crates/sim-session/src/ticker/turn_verbs.rs:489-499`: `exec_draw_talisman_turn_verb` unconditionally requires `tpl_id` in `p.known_talisman_patterns`, rejecting all starter (`requires_pattern: false`) talismans with `unknown_pattern`. Bypass `known_talisman_patterns` when `!tdef.requires_pattern`. |
| **`XCR-P0-03`** | **P0** | Rust `sim-session` | `N19-P0-3`, `X04-P0-06`, `N19-P1-13` | (1) `v2/crates/sim-session/src/actions/abode_herbs.rs:190-230`: `op_harvest_and_replant` uses the *replanted* herb's `hdef` (`name`, `base_value`) on the *harvested* `old_herb` item (LT dup exploit) and allows free zero-seed replant. Look up `old_hdef` for the harvested item and enforce seed ownership. (2) `actions/economy_craft.rs:548-580`: `handle_plant_herb` removes the seed item **before** checking `plot_occupied` — move occupancy check before seed consumption. (3) `actions/economy_craft.rs:600-620`: `handle_harvest_herb` only reads `p.extras["herb_plots"]` and fails with `invalid_plot` on all v1/Y200-imported planted herbs stored on `ItemRecord.plot` — migrate or handle `ItemRecord.plot` identically. |
| **`XCR-P1-01`** | **P1** | Rust `sim-session` | `N19-P1-6` | `v2/crates/sim-session/src/actions/refining_talisman_ops.rs:315-345`: `op_toggle_utility_talisman` reads non-existent JSON key `"use_kind"` instead of `"use"`, bypassing utility-context validation. Check `"use"` (matching `crafting_talismans.json`). |
| **`XCR-P1-02`** | **P1** | Rust `sim-session` | `N19-P1-8` | `v2/crates/sim-session/src/views/craft_abode_workshop.rs` (`build_beasts_detail`): Truncates `feed_item_ids` to first 30 mixed material/pill/core/herb items, starving `beast_core` items and disabling Beast feeding. Prioritize `beast_core` first and raise/remove the 30-item mixed cap. |
| **`XCR-P1-03`** | **P1** | Rust `sim-session`/`sim-world` | `X04-P1-10` | `ItemRecord.tier` is produced 0-based by some paths and 1-based by others (`craft_abode_workshop.rs:49` `unwrap_or(1)` vs `0..=4`), causing +1 tier display and premature `max_tier` lock. Standardize canonical `ItemRecord.tier` indexing across all producers and views. |
| **`XCR-P1-04`** | **P1** | Rust `sim-session` | `X04-P1-11` | `v2/crates/sim-session/src/actions/observer.rs:98-100`: Resuming mortal play from non-detached Observer Mode sets `playthrough_mode = "mortal"`, which `actions/story_life.rs:182-189` (`succeed_life_cmd`) later rejects with `continue_not_enabled`. Preserve `"continue"` mode across Observer toggles and allow post-death detach cleanly in `observer.rs:54-77`. |
| **`XCR-P1-05`** | **P1** | Rust `sim-session` | `N01-P1-1` | `v2/crates/sim-session/src/host_frontend.rs:198-203`: `frontend_block_to_state` clamps `observer_map_lens` to 4 strings (`sect_realms|qi_density|population|tax_base`), silently rejecting 5 of 9 UI map lenses (`geography`, `great_projects`, `trade_routes`, `danger_beasts`, `regions`). Accept all 9 UI lenses (and all 10 v1 oracle lenses). |
| **`XCR-P1-06`** | **P1** | `RC5_07` (`MapBottomBar`/`MapLensPopover`) | `N17-P1-07` | `ui/hud/MapBottomBar.tsx:98-103`, `ui/hud/MapLensPopover.tsx:183-188`: `localized()` calls `l10n.t(key)` which falls back to `en.po` on missing `zh_CN.po` keys, discarding all 27 inline Chinese labels. Check `l10n.hasExactKey(locale, key)` (or skip `l10n.t` fallback when inline `zh` is supplied for `zh_CN`) and support `en_PSEUDO`. |
| **`XCR-P2-01`** | **P2** | Rust `sim-session` | `N19-P2-10` | `actions/turn_cult_trib.rs` (`run_tribulation_step`): Ignores `StatSheet` `talisman_keep_pct`, `offense_prep`/`defense_prep`, and Phù Bảo safety latch / reserved state. Wire combat prep & keep rules into tribulation execution. |
| **`XCR-P2-02`** | **P2** | `RC5_07` (`MapScene`) | `X01-15` | `render/map/map_scene.ts` / `App.tsx:327-350`: Campaign map camera position & zoom reset on every return from Fight or Dao Do. Persist `{ x, y, zoom }` in module/session state across `MapScene` unmount/remount. |
| **`XCR-P2-03`** | **P2** | `RC5_07` (`MapContextMenu`) | `H18-P2-4`, `N01-P3-1` | `ui/hud/MapContextMenu.tsx:194`: Sends excess `label` property on `OutlinerPinDto` (stripped on wire decode). Remove `label` from `outliner_pins_structured` payload (and close menu after Travel/Blink/Watch per `N18-P3-6`). |
| **`XCR-P3-01`** | **P3** | Rust `sim-session` | `N19-P3-3` | `v2/crates/sim-session/src/views/dao.rs:615`: Hashes preview `glimpse_offers` with `session.seed` instead of `host.seed`, allowing preview-vs-roll divergence on loaded saves. Hash with `host.seed`. |

### 6.2 Companion Cross-Crate Halves for `RC508-*` Root Causes

#### A. Rust `sim-api` / `sim-session` / `bridge-types` Companion Contracts (All Verified Against Live Structs)
1. **Missing DTO Fields to Add to `sim-api` & Regenerate `bridge-types`:**
   - `DaoDoView` (`RC508-P0-05`): `has_pending_glimpse: bool` (+ optional `pending_glimpse_way_id`).
   - `DaoSideTreeDto` (`RC508-P2-27`, `RC508-P2-32`): `free_remaining: u32`, `free_available: bool`.
   - `ViewReq::DaoWayGraph` (`RC508-P2-26`): `person_id: Option<String>`.
   - `CharacterView` (`RC508-P0-07`, `RC508-P1-33`): `co_residing: bool`, `known_manuals: Vec<...>` (for `set_cong_phap_slot`), `sect_rank_id: Option<String>`.
   - `CharacterTieSummaryDto` (`RC508-P2-32`): `age: f64`, `realm_index: i32`, `alive: bool`, `sex: String`.
   - `ItemCardDto` (`RC508-P1-36`, `RC508-P1-37`, `RC508-P2-32`): `reserved: bool`, `consigned: bool`, `is_phu_bao: bool`, `is_natal: bool`.
   - `FormationBoardView` & `TalismanItemDto` (`RC508-P1-21`, `RC508-P1-23`): `offense_talisman`, `defense_talisman`; `template_id`, `use_kind`, `active_contexts: Vec<String>`.
   - `AbodeWorkDto` & `AbodeDetailView` (`RC508-P1-28`, `RC508-P1-29`): `level: u32`, `max_level: u32`; `price_mult: f64`, rented-residence state, plus `leave_abode` command.
   - `InsectColonyDto` (`RC508-P1-25`): `breed_target: Option<u32>`, `realm_index: i32`.
   - `RefiningItemDto` & `RefiningDetailView` (`RC508-P1-27`): `template_id: Option<String>`; include unknown craftable blueprints (`known: bool`) and `p.sealing_job` in `build_refining_detail`.
   - `TribulationDetailView` (`RC508-P1-32`): Populate post-trigger `boss_id` & `replay_fight_id` (preserving pre-trigger boss secrecy), stop falling back to `ket_dan_to_nguyen_anh` for Realms 0–1.
   - `SuccessionDetailView` & `HeirCandidateDto` (`RC508-P1-36`): `karma_total: i64`, `can_retire_peacefully: bool`; `karma_cost: i64`.
   - `MarketView` (`RC508-P1-37`): `is_local_market: bool`, `cargo_weight: f64`, `cargo_capacity: f64`, `claim_box_count: u32`, `has_shadow_desk: bool`, `shadow_fence_mult: f64`, `shadow_lots: Vec<ShadowLotDto>`.
   - `AuctionDetailView` & `AuctionLotDto` (`RC508-P1-38`): `player_entered: bool`; `leader_name: Option<String>`.
   - `SectView` & `PlaceDetailView` (`RC508-P0-06`, `RC508-P1-41`): `SectView.treasury_shop`, `SectView.cong_phap_manuals`; `PlaceDetailView.hall_of: Option<String>`.
   - `QuestSummaryDto` & `QuestBoardSlotDto` (`RC508-P1-44`, `RC508-P2-40`): `target_place_id`, `target_province_id`, `progress_pct`; `board_name`, `is_local`.
   - `TieRowDto` & `RelationshipsView` (`RC508-P1-42`, `RC508-P2-41`): `debt_strength: f64`, `target_age: f64`, `co_residing: bool`, `is_disciple: bool`; `person_name: String`.
   - `ProvinceGreatProjectDto` (`RC508-P1-40`): `public_access: bool`.
   - `WorldLegendsView`, `EconomyDetailView`, `RankingRowDto`, `NewsRowDto`, `ObserverDashboardView` (`RC508-P1-13`, `RC508-P1-45`, `RC508-P2-20`, `RC508-P2-37..41`): `wars`, `relics`, `legends_total`, `fallen_legends_total`, `age`; `sect_treasuries` & remove `.take(30)` cap in `craft_abode_extra.rs:144`; `entity_labels`; `arcs`, `memorials`, `milestones`.
   - `Command::BarterCommit` (`RC508-P1-39`): Add `boot_lt: i64`, `boot_dir: String`.
2. **Rust Action/Config Fixes Paired With `RC508-*`:**
   - `host_frontend.rs:190-193` (`RC508-P2-10`): Accept `"2x"` in `observer_last_run_speed`.
   - `host_views.rs:355-359` (`RC508-P1-03`): Match `observer_mode` consistently with `TravelerFilter`.
   - `SettingsView::apply_patch` (`RC508-P2-13`): Clamp `tooltip_close_grace >= 0.3`.
   - `actions/world_misc.rs:87-96` (`RC508-P1-38`): Make `watch_auction` toggle insert/remove cleanly.
   - `actions/world_misc_auction.rs:182-187` (`RC508-P1-37`): Apply per-hub black-market fence multiplier (`l42`/`l35`/`l1064`) instead of only `default_fence_buyback_mult`.
   - `actions/abode_beasts.rs:212-239` (`RC508-P1-25`): Clamp `cull_colony` keep count to `1..=pop.saturating_sub(1)` (rejecting `keep == 0` zombie colonies).
   - `actions/sects_shop.rs:41,269` (`RC508-P0-06`): Look up `gd.sects_teaching.cong_phap` for `learn_manual_cmd` and real treasury shop items for `buy_item_cmd`.
   - `actions/refining_talisman_ops.rs` (`RC508-P1-23`, `RC508-P1-24`): Allow unslotting & guarding slotted talismans and advance `p.sealing_job`.
   - `views/fight_compile_beast.rs` (`RC508-P2-30`): Respect `PersonRecord.family_id` set by `op_hatch_egg`.
   - **Out-of-Scope Cross-Ref Note (from `R5_H18`, not counted in `RAW_INPUT`):** `v2/crates/sim-session/src/god_mode/ops_world_sects.rs:466-515` (`found_sect`) checks `start_raw.is_finite()` at line `513` *after* mutating `WorldDb` — move the finiteness check before any mutation.

#### B. Desktop Electron Companion Handoffs
- `v2/apps/desktop/src/main/sim-process.js` & `sim-protocol.js` (`RC508-P0-04`, `RC508-P2-05`): Always emit `domainCode` on `invalid_command` replies and align `READ_ONLY_COMMANDS` with `wasm_worker.ts`.
- `v2/apps/desktop/src/main/ipc-handlers.ts:130-136` (`RC508-P0-03`): Confirm coalesced restart delivery preserves caller `nonce` across `brokerSimPort` retries.

#### C. `RC5_07` (Render / Audio / Map-HUD) Companion Handoffs
- `audio/audio_runtime.ts:214` (`RC508-P0-02`): Initialize `worldCtx.onTitleScreen` accurately or honor explicit `false` updates without sticky OR.
- `render/dao_do/dao_events.ts` (`RC508-P1-22`): Ignore modifier-key shortcuts (`ctrlKey`/`metaKey`/`altKey`) and respect `isInputBlocked()` callback from `DaoDoScreen`.
- `render/fx/non_combat_fx*.ts` (`RC508-P1-35`): Fix per-frame flipbook listener stampede, double vignette, and non-conserving crop in `NonCombatFxController`.
- `ui/hud/MapContextMenu.tsx` (`RC508-P1-16`, `RC508-P3-11`, `XCR-P2-03`): Support fresh re-pick on outside right-click, close menu after Travel/Blink/Watch, and drop excess `label` on `OutlinerPinDto`.

---

## 7. Rejected False Positives (`FP-01` .. `FP-04`)

| ID | Raw Source | Claim | Proof of False Positive (Direct Live Code Verification) |
|---|---|---|---|
| **`FP-01`** | `R5_H17 P2-3` | "`use_view.ts` passes no `timeoutMs` and has no hook-level timeout, risking infinite hangs" | `client/port_protocol.ts:18,246` defines `DEFAULT_RPC_TIMEOUT_MS = 30_000` and applies `this.defaultTimeoutMs` inside `PortRpcSession` on every `post()` call used by both `ElectronGameClient` and `WasmWorkerGameClient`. `use_view.ts:245` inherits the 30 s timeout automatically. |
| **`FP-02`** | `R5_H18 P3-6` | "`PlaceholderArt.tsx:34-48` uses CSS keyword `magenta` and `hsl(300 100% 50% / 0.42)`" | Zero raw `#hex` literals; intentionally reproduces v1's unmistakable `Color("#FF00FF")` missing-asset hazard stripes (documented in `PlaceholderArt.tsx:1-6` and `R5_H18` itself). |
| **`FP-03`** | `R5_H19 P3-05` | "Tight LOC headroom watchlist (`FightScreen.tsx` 599, `DaoDoScreen.tsx` 582, etc.)" | All 57 `8B` files are `<= 600` LOC (0 actual violations). Tracked as a Wave 12 pre-edit extraction guardrail in §1, not a defect. |
| **`FP-04`** | `R5_H20 P3-08` | "LOC headroom watchlist (`market/route.tsx` 574, `sect/route.tsx` 571, etc.)" | All 46 `8C` files are `<= 600` LOC (0 actual violations). Tracked as a Wave 12 pre-edit extraction guardrail in §1, not a defect. |

---

## 8. Complete 249-Finding Traceability Matrix (Zero Dropped Findings)

Every single raw finding across all 12 reports maps 1-to-1 to a primary consolidated ID below (`132` unique root causes + `4` false positives + `113` merged duplicates = `249`):

- **`R5_N17` (26):** `P1-01`->`RC508-P0-03`, `P1-02`->`RC508-P0-03`, `P1-03`->`RC508-P0-04`, `P1-04`->`RC508-P1-01`, `P1-05`->`RC508-P1-02`, `P1-06`->`RC508-P1-03`, `P1-07`->`XCR-P1-06`, `P1-08`->`RC508-P1-04`, `P1-09`->`RC508-P1-05`, `P1-10`->`RC508-P1-06`, `P2-01`->`RC508-P2-01`, `P2-02`->`RC508-P1-09`, `P2-03`->`RC508-P2-02`, `P2-04`->`RC508-P2-03`, `P2-05`->`RC508-P2-04`, `P2-06`->`RC508-P2-06`, `P2-07`->`RC508-P2-07`, `P2-08`->`RC508-P2-08`, `P2-09`->`RC508-P2-09`, `P2-10`->`RC508-P1-04`, `P3-01`->`RC508-P3-01`, `P3-02`->`RC508-P2-23`, `P3-03`->`RC508-P1-01`, `P3-04`->`RC508-P3-02`, `P3-05`->`RC508-P3-03`, `P3-06`->`RC508-P3-04`.
- **`R5_H17` (19):** `P1-1`->`RC508-P0-04`, `P1-2`->`RC508-P0-03`, `P1-3`->`RC508-P1-02`, `P1-4`->`RC508-P1-12`, `P2-1`->`RC508-P1-01`, `P2-2`->`RC508-P1-04`, `P2-3`->`FP-01`, `P2-4`->`RC508-P2-04`, `P2-5`->`RC508-P1-06`, `P2-6`->`RC508-P0-03`, `P2-7`->`RC508-P2-02`, `P2-8`->`RC508-P2-11`, `P3-1`->`RC508-P2-23`, `P3-2`->`RC508-P0-04`, `P3-3`->`RC508-P3-01`, `P3-4`->`RC508-P3-05`, `P3-5`->`RC508-P3-06`, `P3-6`->`RC508-P3-07`, `P3-7`->`RC508-P3-08`.
- **`R5_N18` (27):** `P0-1`->`RC508-P0-01`, `P1-1`->`RC508-P1-08`, `P1-2`->`RC508-P1-09`, `P1-3`->`RC508-P1-10`, `P1-4`->`RC508-P1-12`, `P1-5`->`RC508-P1-13`, `P1-6`->`RC508-P1-14`, `P1-7`->`RC508-P1-15`, `P1-8`->`RC508-P1-16`, `P2-1`->`RC508-P1-12`, `P2-2`->`RC508-P2-12`, `P2-3`->`RC508-P1-13`, `P2-4`->`RC508-P2-14`, `P2-5`->`RC508-P2-13`, `P2-6`->`RC508-P2-15`, `P2-7`->`RC508-P2-24`, `P2-8`->`RC508-P1-11`, `P2-9`->`RC508-P2-16`, `P2-10`->`RC508-P2-17`, `P2-11`->`RC508-P2-18`, `P2-12`->`RC508-P1-17`, `P3-1`->`RC508-P3-09`, `P3-2`->`RC508-P2-15`, `P3-3`->`RC508-P3-10`, `P3-4`->`RC508-P2-23`, `P3-5`->`RC508-P2-13`, `P3-6`->`RC508-P3-11`.
- **`R5_H18` (20):** `P1-1`->`RC508-P1-10`, `P1-2`->`RC508-P1-10`, `P1-3`->`RC508-P1-16`, `P2-1`->`RC508-P2-12`, `P2-2`->`RC508-P2-13`, `P2-3`->`RC508-P2-14`, `P2-4`->`XCR-P2-03`, `P2-5`->`RC508-P1-09`, `P2-6`->`RC508-P0-01`, `P2-7`->`RC508-P2-15`, `P2-8`->`RC508-P2-17`, `P2-9`->`RC508-P1-13`, `P2-10`->`RC508-P2-19`, `P3-1`->`RC508-P3-01`, `P3-2`->`RC508-P3-12`, `P3-3`->`RC508-P2-14`, `P3-4`->`RC508-P2-15`, `P3-5`->`RC508-P0-01`, `P3-6`->`FP-02`, `P3-7`->`RC508-P2-23`.
- **`R5_N19` (35):** `P0-1`->`RC508-P0-05`, `P0-2`->`XCR-P0-02`, `P0-3`->`XCR-P0-03`, `P1-1`->`RC508-P1-18`, `P1-2`->`RC508-P1-21`, `P1-3`->`RC508-P1-21`, `P1-4`->`RC508-P1-22`, `P1-5`->`RC508-P1-23`, `P1-6`->`XCR-P1-01`, `P1-7`->`RC508-P1-24`, `P1-8`->`XCR-P1-02`, `P1-9`->`RC508-P1-26`, `P1-10`->`RC508-P1-27`, `P1-11`->`RC508-P1-28`, `P1-12`->`RC508-P1-29`, `P1-13`->`XCR-P0-03`, `P1-14`->`RC508-P1-30`, `P1-15`->`RC508-P1-32`, `P1-16`->`RC508-P1-32`, `P1-17`->`RC508-P1-33`, `P2-1`->`RC508-P1-18`, `P2-2`->`RC508-P2-25`, `P2-3`->`RC508-P2-26`, `P2-4`->`RC508-P2-27`, `P2-5`->`RC508-P1-23`, `P2-6`->`RC508-P2-30`, `P2-7`->`RC508-P1-25`, `P2-8`->`RC508-P1-27`, `P2-9`->`RC508-P2-31`, `P2-10`->`XCR-P2-01`, `P2-11`->`RC508-P2-32`, `P2-12`->`RC508-P2-33`, `P3-1`->`RC508-P3-14`, `P3-2`->`RC508-P2-24`, `P3-3`->`XCR-P3-01`.
- **`R5_H19` (22):** `P1-01`->`RC508-P0-05`, `P1-02`->`RC508-P1-23`, `P1-03`->`RC508-P1-25`, `P1-04`->`RC508-P1-21`, `P1-05`->`RC508-P1-30`, `P1-06`->`RC508-P1-28`, `P1-07`->`RC508-P1-27`, `P1-08`->`RC508-P1-33`, `P2-01`->`RC508-P1-18`, `P2-02`->`RC508-P2-28`, `P2-03`->`RC508-P1-22`, `P2-04`->`RC508-P2-29`, `P2-05`->`RC508-P2-25`, `P2-06`->`RC508-P1-29`, `P2-07`->`RC508-P2-30`, `P2-08`->`RC508-P1-31`, `P2-09`->`RC508-P1-27`, `P3-01`->`RC508-P3-15`, `P3-02`->`RC508-P2-32`, `P3-03`->`RC508-P3-16`, `P3-04`->`RC508-P2-25`, `P3-05`->`FP-03`.
- **`R5_N20` (32):** `P0-01`->`XCR-P0-01`, `P0-02`->`RC508-P0-08`, `P1-01`->`RC508-P1-10`, `P1-02`->`RC508-P1-10`, `P1-03`->`RC508-P1-11`, `P1-04`->`RC508-P1-36`, `P1-05`->`RC508-P1-02`, `P1-06`->`RC508-P0-01`, `P1-07`->`RC508-P1-37`, `P1-08`->`RC508-P1-38`, `P1-09`->`RC508-P1-40`, `P1-10`->`RC508-P0-09`, `P1-11`->`RC508-P1-42`, `P1-12`->`RC508-P1-43`, `P1-13`->`RC508-P1-44`, `P1-14`->`RC508-P1-17`, `P1-15`->`RC508-P1-46`, `P1-16`->`RC508-P1-45`, `P2-01`->`RC508-P2-34`, `P2-02`->`RC508-P2-34`, `P2-03`->`RC508-P2-35`, `P2-04`->`RC508-P2-20`, `P2-05`->`RC508-P2-36`, `P2-06`->`RC508-P2-37`, `P2-07`->`RC508-P2-38`, `P2-08`->`RC508-P2-21`, `P2-09`->`RC508-P2-40`, `P2-10`->`RC508-P2-41`, `P3-01`->`RC508-P3-18`, `P3-02`->`RC508-P2-23`, `P3-03`->`RC508-P3-13`, `P3-04`->`RC508-P3-19`.
- **`R5_H20` (31):** `P1-01`->`RC508-P1-46`, `P1-02`->`RC508-P1-46`, `P1-03`->`RC508-P1-39`, `P1-04`->`RC508-P1-41`, `P1-05`->`RC508-P1-37`, `P1-06`->`RC508-P1-40`, `P1-07`->`XCR-P0-01`, `P1-08`->`RC508-P1-44`, `P1-09`->`RC508-P0-08`, `P2-01`->`RC508-P2-36`, `P2-02`->`RC508-P0-06`, `P2-03`->`RC508-P0-09`, `P2-04`->`RC508-P1-37`, `P2-05`->`RC508-P1-37`, `P2-06`->`RC508-P1-37`, `P2-07`->`RC508-P1-42`, `P2-08`->`RC508-P1-40`, `P2-09`->`RC508-P2-37`, `P2-10`->`RC508-P1-45`, `P2-11`->`RC508-P1-38`, `P2-12`->`RC508-P2-39`, `P2-13`->`RC508-P2-38`, `P2-14`->`RC508-P1-44`, `P3-01`->`RC508-P1-43`, `P3-02`->`RC508-P3-20`, `P3-03`->`RC508-P3-21`, `P3-04`->`RC508-P3-22`, `P3-05`->`RC508-P3-23`, `P3-06`->`RC508-P3-18`, `P3-07`->`RC508-P1-46`, `P3-08`->`FP-04`.
- **`R5_X04` Web UI/Wire (21):** `P0-02`->`RC508-P0-03`, `P0-05`->`RC508-P0-04`, `P0-06`->`XCR-P0-03`, `P0-07`->`RC508-P0-09`, `P0-08`->`RC508-P0-07`, `P1-03`->`RC508-P1-10`, `P1-04`->`RC508-P1-09`, `P1-05`->`RC508-P1-33`, `P1-06`->`RC508-P1-39`, `P1-07`->`RC508-P1-36`, `P1-08`->`RC508-P1-34`, `P1-09`->`RC508-P1-07`, `P1-10`->`XCR-P1-03`, `P1-11`->`XCR-P1-04`, `P1-12`->`RC508-P1-13`, `P1-13`->`RC508-P1-46`, `P2-01`->`RC508-P2-05`, `P2-03`->`RC508-P2-23`, `P2-04`->`RC508-P2-39`, `P2-06`->`RC508-P1-40`, `P3-02`->`RC508-P0-06`.
- **`R5_X01` Web UI/Callers (10):** `X01-01`->`RC508-P0-02`, `X01-02`->`RC508-P1-31`, `X01-05`->`RC508-P1-16`, `X01-08`->`RC508-P1-19`, `X01-09`->`RC508-P1-20`, `X01-10`->`RC508-P1-22`, `X01-11`->`RC508-P1-35`, `X01-15`->`XCR-P2-02`, `X01-16`->`RC508-P2-22`, `X01-19`->`RC508-P3-17`.
- **`R5_N01` Web UI/Wire (5):** `P1-1`->`XCR-P1-05`, `P1-2`->`RC508-P1-03`, `P2-2`->`RC508-P2-10`, `P3-1`->`XCR-P2-03`, `P3-2`->`RC508-P2-13`.
- **`R5_N15` Web UI (1):** `P1-1`->`RC508-P1-16`.
