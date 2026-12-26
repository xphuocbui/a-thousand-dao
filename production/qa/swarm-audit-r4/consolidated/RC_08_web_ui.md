# RC_08: Consolidated Root-Cause Plan — Web UI & 42 Windows
RAW_INPUT: P0=27 P1=116 P2=103 P3=59
ROOT_CAUSES: P0=20 P1=47 P2=16 P3=10 FALSE_POSITIVES=1 DUPLICATES_MERGED=211

> **Audit Scope & Method:** Consolidated all **305** raw Web UI & Wire findings across `R4_N17` (31), `R4_H17` (25), `R4_N18` (34), `R4_H18` (31), `R4_N19` (45), `R4_H19` (33), `R4_N20` (42), `R4_H20` (37), and `R4_C04` Web UI & Wire items (27; the 8 pure Desktop/Edge/Tools items in `R4_C04` are tracked under Cross-Crate Handoffs). Every finding was interrogated directly against live v2 source (`v2/apps/web/src/**`, `v2/packages/bridge-types/**`, `v2/crates/sim-{api,session,world,story}/**`, `v2/apps/desktop/src/**`, `assets/data/*.json`, `assets/l10n/ui/*.po`) and v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle\src\ui\`).
> **Baseline Gates Verified Clean:** `0` raw `#hex` / `rgb()` / `hsl()` outside `v2/apps/web/src/theme/`; `0` font sizes `< 10px`; `0` files `> 600` LOC in `v2/apps/web/src/`; `0` missing static `/assets/...` files on disk. **LOC Watchlist (`>= 570` LOC — extract helpers when adding code):** `HudOverlaysMount.tsx` (599), `App.tsx` (595), `DaoDoScreen.tsx` (592), `tribulation/route.tsx` (586), `EventDialogueModal.tsx` (584), `window_runtime.ts` (582), `GameMenuOverlay.tsx` (582), `succession/route.tsx` (582), `use_world_session.ts` (576), `FightScreen.tsx` (570).

---

## P0 Root Causes

### RC08-P0-01 [8A] Duplicate object literal key in `zh_ui_dict_b.ts` (`TS1117` build breaker + raw `(rob)` leak)
- **Sources merged:** `N17:P0-1`, `H17:P2-6` (2 -> 1)
- **Evidence:** `v2/apps/web/src/l10n/zh_ui_dict_b.ts:158` (`"seize spoils and refuse mercy (verb: rob).": "夺取战利品并拒绝宽恕。",`) and `:190` (`"...": "夺取战利品并拒绝宽恕（rob）。",`) define the exact same key in `ZH_UI_DICT_B`, breaking `tsc --noEmit` with `TS1117` and shadowing the clean Chinese line with raw `(rob)`.
- **v1 Parity:** Zero duplicate localization keys; no raw English verb tags in `zh_CN`.
- **Root-Cause Fix Spec (8A):** Delete line `:190` in `v2/apps/web/src/l10n/zh_ui_dict_b.ts` (keeping `:158`), and add a static unit assertion verifying zero intra-file or cross-file duplicate keys across `ZH_CORE_GLOSSARY`, `ZH_UI_DICT_A`, and `ZH_UI_DICT_B`.

### RC08-P0-02 [8A / Wire] Stale `@ttd/bridge-types/dist` breaks wire type contract
- **Sources merged:** `C04:P0-3` (1 -> 1)
- **Evidence:** `v2/packages/bridge-types/package.json:7-10` exports `./dist/index.d.ts`, but `dist/` lags behind `src/`:
  - Missing files: `FocusBaselineDto`, `OutlinerPinDto`.
  - `dist/client.d.ts:12` omits `"en_PSEUDO"` present in `src/client.ts:14`.
  - 6 generated DTOs differ: `Command` (missing `"attempt_ascension"`), `FrontendBlock` (missing `first_steps_*`, `*_structured`), `MapPlacePin` (missing `project_*`), `TravelerScope` (missing `"arc_leads"`, `"elites"`), `ViewReq` (missing `auction_id`, `partner_id`), `WorldSummaryView` (missing `in_calamity`, `player_at_war`).
- **Root-Cause Fix Spec (8A / Cross-Crate):** Rebuild `@ttd/bridge-types` (`dist/` from `src/`) after Wave 11 `sim-api` DTO updates and add a `src/` vs `dist/` freshness check to `v2/tools/v2_check.py`.

### RC08-P0-03 [8A] `TRAVELER_ORDER` narrowed to 3 values (`TS2345` compile error & broken cycling)
- **Sources merged:** `N17:P0-2`, `H17:P1-1` (2 -> 1)
- **Evidence:** `v2/apps/web/src/ui/shell/shell_host_helpers.ts:116` declares `export const TRAVELER_ORDER = ["off", "watched", "all"] as const;`, omitting `"arc_leads"` and `"elites"`. At `v2/apps/web/src/App.tsx:301`, `TRAVELER_ORDER.indexOf(session.travelerScope)` fails `TS2345` once `bridge-types/dist` is current, and at runtime snaps `"arc_leads"`/`"elites"` straight back to `"off"` (`(-1 + 1) % 3 === 0`).
- **v1 Parity:** `oracle/src/ui/greybox/map_screen.gd:534` uses `["off", "watched", "arc_leads", "elites"]`; v2 `sim-api/src/frontend_block.rs:12`, `MapBottomBar.tsx:71-79`, and `MapLensPopover.tsx:106-117` support all 5 scopes.
- **Root-Cause Fix Spec (8A):** Change `shell_host_helpers.ts:116` to `export const TRAVELER_ORDER: readonly TravelerScope[] = ["off", "watched", "arc_leads", "elites", "all"];` (also regenerate stale `v2/tests/sim-oracle-tests/bindings/TravelerScope.ts`).

### RC08-P0-04 [8A] `esc_router.ts` swaps `modal_open` above `in_fight`, breaking 10,240/40,960 oracle rows & Gate-4 `RM4`
- **Sources merged:** `N17:P0-3`, `H17:P2-1`, `C04:P3-3` (3 -> 1; H17/C04's "keep swap" recommendation is **REJECTED** — see Rejected False Positives)
- **Evidence:** `v2/apps/web/src/ui/shell/esc_router.ts:76-81` checks `if (input.modal_open) return "modal";` BEFORE `if (input.in_fight) return "settings";`. This fails **10,240 / 40,960** rows in `v2/apps/web/scripts/test-shell-units.mjs:46-102` (`esc_router_truth.json`) AND breaks `RM4_esc_router_branch_flip` in `v2/tools/run_rust_mutation_gate.py:157-189` (0 matches because `in_fight` moved between `modal_open` and `const focus`).
- **Exact Design Resolution (Fight+Settings Deadlock-Free + 40,960/40,960 PASS):** `v2/apps/web/src/ui/hud/use_shell_hotkeys.ts:109-110` ALREADY computes `const inFight = fullScreenState.visible && fullScreenState.active?.kind === "fight" && !modalOpen;`. Thus whenever Fight + Settings (or any modal) are both open, the caller passes `{ in_fight: false, modal_open: true }` -> `routeEsc` returns `"modal"` and closes Settings cleanly with zero deadlock.
- **v1 Parity:** `oracle/src/ui/hud/esc_router.gd:22-25` checks `in_fight` first, `modal_open` second.
- **Root-Cause Fix Spec (8A):** Restore `if (input.in_fight) { return "settings"; }` BEFORE `if (input.modal_open) { return "modal"; }` in `v2/apps/web/src/ui/shell/esc_router.ts:76-81`. Keep `&& !modalOpen` in `use_shell_hotkeys.ts:110` and add a unit test confirming Fight + Settings closes Settings via `use_shell_hotkeys` input projection while `esc_router_truth.json` passes `40,960 / 40,960` and `RM4` matches once.

### RC08-P0-05 [8A + 8C] Post-death Succession dual failure: broken fail-closed default, lock bypasses, AND permanent post-resolution softlock
- **Sources merged:** `N17:P0-4`, `N17:P0-5`, `N17:P1-8`, `H17:P1-4`, `N20:P0-1`, `C04:P0-1`, `C04:P1-1` (7 -> 1)
- **Evidence:**
  1. **Broken fail-closed default & unit test:** `v2/apps/web/src/ui/shell/full_screen_host.ts:127-128` changed `action.postDeathSuccession ?? true` to `?? false`, breaking `test-shell-units.mjs:279-290` and unlocking Succession if any caller omits `postDeathSuccession`.
  2. **Lock bypasses:** `fullScreenHostReducer` `case "open"` (`:123-144`) never guards `isFullScreenLocked(state)`; `ShellWindowHosts.tsx:184-195`, `App.tsx:312-317,550-558`, `use_shell_hotkeys.ts:279-302` (post-`await`), and `shell_nav_effects.ts:171,194` (skipping lock for `cleanKind === "succession"` with `section: ""`) can overwrite/unlock a locked screen; `WindowIconRail` lacks `inert`/`aria-hidden` while `FullScreenHost` covers it.
  3. **Permanent softlock on completion:** When `succeed_life`, `set_observer_mode { detach: true }`, `end_playthrough`, or `finalize_sandbox_death` succeeds in `v2/apps/web/src/ui/windows/succession/route.tsx:125-145,288-302`, nothing dispatches `{ type: "close" }` or unlocks `postDeathSuccession`. `handleLivingExit()` (`:148-156`) queries the unrendered `[data-testid="btn-fullscreen-back"]` and falls back to synthetic `Escape`, which `full_screen_host.ts:242-244` ignores forever.
- **v1 Parity:** `oracle/src/ui/greybox/map_screen.gd:15198-15203,16531-16555` derives lock state from live `status == STATUS_SUCCESSION` and immediately closes `_full_screen_host` + syncs chrome on `succession_done`.
- **Root-Cause Fix Spec (8A + 8C):**
  1. *(8A)* In `full_screen_host.ts:127-128`, restore `action.postDeathSuccession ?? true`. Guard `case "open"` with `if (isFullScreenLocked(state) && action.kind !== state.active?.kind) return state;` (preserves `test-shell-units.mjs:292` same-kind `{ kind: "succession", postDeathSuccession: false }` test while blocking escapes to any other full screen!).
  2. *(8A)* Bind `closeActiveFullScreen()` & `syncFullScreenBackVisible(visible)` in `window_runtime.ts` / `shell_nav_effects.ts` (dispatching `{ type: "close" }` and `{ type: "set_back_visible", visible }` + clearing `postDeathSuccession` when unlocking); guard `routeNav`, `handleOpenLauncher`, `App.tsx:312,550`, and `use_shell_hotkeys.ts:280` against `isFullScreenLocked`; set `inert` / `aria-hidden={activeFull !== null}` on `WindowIconRail` and background `<main>`.
  3. *(8C)* In `succession/route.tsx:125-156,288-302`, call `closeActiveFullScreen()` on `res.ok` for `succeed_life`, `set_observer_mode`, `end_playthrough`, and `finalize_sandbox_death` (plus `invQuery.refetch()`), sync `postDeath` lock from `data.post_death`, and replace `handleLivingExit()`'s DOM `.click()` with `closeActiveFullScreen()`.

### RC08-P0-06 [8A] End-Turn & Auto-Advance invert `observer_only` and ignore open modals/fights/blockers
- **Sources merged:** `N17:P1-1`, `H17:P1-2`, `H17:P1-3`, `C04:P0-2` (4 -> 1)
- **Evidence:**
  1. `v2/apps/web/src/App.tsx:505` hardcodes `onNextSeason={() => void handleNextSeason(false)}`, bypassing `use_world_session.ts:508`'s fallback (`observerModeRef.current || !hasPlayerRef.current`). Clicking End Turn in Observer Mode dispatches `run_turn_verb`, rejected by `v2/crates/sim-session/src/host_commands.rs:325-327` (`observer_mode`).
  2. `v2/apps/web/src/App.tsx:260` hardcodes `handleNextSeasonRef.current(true)` in auto-advance `setInterval`. In **mortal play**, toggling Play sends `pass_season { observer_only: true }`, skipping cultivation, selected Focus verb, and `pending_blocker_reply()` (`host_commands.rs:36-41`).
  3. The `setInterval` at `App.tsx:257-263` only checks `!busyRef.current`, advancing world seasons behind open Settings, Game Menu, Fight, Succession, or blocking Z7 overlays.
- **v1 Parity:** `oracle/src/ui/turn/turn_controller.gd` executes mortal verbs and blocks on pending cards; `map_screen.gd:20210,20888` hides mortal `_z5` in Observer Mode and gates auto-run on `_is_observer_blocking_modal_open()`.
- **Root-Cause Fix Spec (8A):** In `App.tsx:260` and `:505`, call `handleNextSeasonRef.current()` / `handleNextSeason()` with `undefined` (letting `use_world_session.ts:508` derive `observerOnly`), hide mortal `<TurnControls />` when `observerModeActive` is true, and gate the auto-advance interval via a `canAutoAdvanceRef` checking `!busy && !settingsOpen && !fullScreenState.visible && activeOverlays.length === 0`.

### RC08-P0-07 [8A / Desktop Wire] `ElectronGameClient` lacks handshake nonce (StrictMode dead-port race & port leak)
- **Sources merged:** `H17:P0-1`, `N17:P1-3` (2 -> 1)
- **Evidence:** `v2/apps/web/src/main.tsx:12` mounts `<StrictMode>`. Neither `acquireElectronSimPort` (`v2/apps/web/src/client/electron_client.ts:102-177`), `v2/apps/desktop/src/preload/index.ts:48-76`, nor `v2/apps/desktop/src/main/index.ts:288-329,404-414` passes a handshake nonce. Mount 1's `port1` is closed backend-side by Mount 2's `brokerSimPort` (`sim-process.js:691-694`), yet FIFO `portWaiters.shift()` (`electron_client.ts:71`) hands dead `port1` to Mount 2. `port2` is then either dropped silently (wedging all RPCs for 30s) or triggers `onPortRebind`, failing Mount 2's initial `ensureSharedGameDataLoaded()` (`"simulation port rebound"`) and leaving a permanent error banner (`use_world_session.ts:252,281`). Unmatched ports when `portWaiters.length === 0` (`electron_client.ts:73-74`) are never `.close()`d.
- **Root-Cause Fix Spec (8A + Desktop Handoff):** Pass monotonic `nonce` through `requestSimPort(nonce)` -> `brokerSimPort(win, true, false, nonce)` -> `ttd:sim-port` payload (`nonce`); match `portWaiters` strictly by `nonce`, immediately `.close()` stale/unmatched ports, clear `errorMessage` on `!info.restarted` reconnect at `use_world_session.ts:252`, and ignore superseded `"simulation port rebound"` boot rejections.

### RC08-P0-08 [8A] `GameMenuOverlay` per-slot Save overwrite enabled when `!hasWorld`, destroying saves with empty `Y0` world
- **Sources merged:** `N18:P0-1` (1 -> 1)
- **Evidence:** `v2/apps/web/src/ui/overlays/GameMenuOverlay.tsx:472` disables `Save New Slot` on `!hasWorld`, but line `:497` (`btn-save-overwrite-${slot.slot_id}`) sets only `disabled={busy}` with zero confirmation. Opening `TitleNewGameModal` -> `Load Save` (`hasWorld === false`) and clicking `Save` on an existing slot overwrites both OPFS and `localStorage` with an empty `Y0` snapshot.
- **v1 Parity:** `oracle/src/ui/overlays/game_menu.gd:48,266` disables save when no active world exists and requires armed two-step overwrite confirmation.
- **Root-Cause Fix Spec (8A):** Change `GameMenuOverlay.tsx:497` to `disabled={busy || !hasWorld}` (paired with two-step confirmation in `RC08-P2-07`).

### RC08-P0-09 [8B] Duplicate JSX attribute `type="button"` in `DaoDoToolbar.tsx` (`TS17001` build breaker)
- **Sources merged:** `N19:P0-01`, `H19:P0-1` (2 -> 1)
- **Evidence:** `v2/apps/web/src/ui/windows/dao_do/DaoDoToolbar.tsx:335-336` repeats `type="button"` on two consecutive lines inside `startOptions.map(...)`, causing hard JSX/TypeScript compile failure (`TS17001`).
- **Root-Cause Fix Spec (8B):** Remove the duplicate `type="button"` line at `DaoDoToolbar.tsx:336`.

### RC08-P0-10 [8B] `DaoDoScreen.tsx` accesses non-existent `SettingsView.colorblind_mode` (`TS2339` build breaker)
- **Sources merged:** `C04:P0-4` (1 -> 1)
- **Evidence:** `v2/apps/web/src/ui/windows/dao_do/DaoDoScreen.tsx:65` reads `settingsQ.data?.colorblind_mode ?? false`, whereas `v2/packages/bridge-types/src/generated/SettingsView.ts` defines `colorblind: boolean` (no `colorblind_mode`), breaking strict typechecking and forcing Dao Do colorblind mode permanently `false`.
- **v1 Parity:** `oracle/src/ui/dao_do/dao_do_screen.gd` reads the canonical `colorblind` preference.
- **Root-Cause Fix Spec (8B):** Change `DaoDoScreen.tsx:65` to `const prefColorblind = settingsQ.data?.colorblind ?? false;`.

### RC08-P0-11 [8B / Cross-Crate] Dao Do Way Glimpse preview/commit seed mismatch, global `glimpse_waiting` lock & missing Decline UI (permanent softlock)
- **Sources merged:** `N19:P0-03`, `H19:P1-10` (2 -> 1)
- **Evidence:**
  1. `v2/crates/sim-session/src/views/dao.rs:607-619` draws preview offers with `glimpse_offers_with_manuals(..., &session.seed.to_string(), ...)`, whereas `v2/crates/sim-session/src/actions/dao.rs:497-504` calls `way_glimpse_offers(..., &format!("{}:{pid}:{slot_index}", ctx.seed), ...)` (different seed & omits `ManualAffinity`).
  2. `actions/dao.rs:505-516` only creates `pending_way_glimpse` (does NOT unlock the Way), which causes `guard_wave3_command` (`actions/mod.rs:480-489`) to reject **every non-`WayApply`/`WayUnallocate` command game-wide** with `glimpse_waiting`.
  3. `DaoDoScreen.tsx:314-332`, `WayGlimpseModal.tsx:346,385`, and `WayPanel.tsx:125,180` close the modal on `way_glimpse`, prematurely play `sfx_way_unlock_guqin`, show no pending-glimpse banner, and never expose `way_apply { way_id: "decline", node_id: 0 }` (`actions/dao.rs:531-565`). At `max_ways` or 0 tree points, the playthrough is permanently softlocked.
- **v1 Parity:** `oracle/src/ui/dao_do/dao_do_screen.gd` / `GS:10220-10255` displays matching offers, requires confirm or Decline, and plays unlock SFX only when unlocked.
- **Root-Cause Fix Spec (8B + `sim-session`/`sim-api`):**
  1. *(Cross-crate)* Unify `actions/dao.rs:497-504` to use `glimpse_offers_with_manuals` with the exact same `GlimpseDrawParams` as `views/dao.rs:607-619`; add `has_pending_glimpse: bool` to `DaoDoView`.
  2. *(8B)* In `WayPanel.tsx` / `WayGlimpseModal.tsx` / `DaoDoScreen.tsx` (keep `DaoDoScreen.tsx <= 600` LOC by placing banner UI in `WayPanel.tsx`), render a persistent `"Pending Way Glimpse"` banner whenever `has_pending_glimpse` is true with `"Confirm Unlock"` (`way_apply(offer.way_id, start_id)`) and `"Decline Glimpse"` (`way_apply("decline", 0)`), keep modal open until resolved or errored, and play `sfx_way_unlock_guqin` only when `nextState.unlocked_ways.length > prevUnlocked.length`.

### RC08-P0-12 [8B] `InsectsTab` `cull_colony` sends `"Keep count"` to a backend that SUBTRACTS `value_i32` (destructive wipe)
- **Sources merged:** `N19:P0-02`, `H19:P1-3` (2 -> 1)
- **Evidence:** `v2/apps/web/src/ui/windows/beasts/InsectsTab.tsx:240-260` labels the input `"Keep count"` / `"Số giữ lại"` and sends `keep` directly as `value_i32`. Rust `v2/crates/sim-session/src/actions/abode_beasts.rs:212-229` computes `population.saturating_sub(qty)`. Asking to keep `90` of `100` kills `90` (leaving `10`); keeping `100` wipes the colony to `0`.
- **v1 Parity:** `oracle/src/ui/windows/beasts_window.gd:3190-3197` prompts for keep count and removes `population - keep`.
- **Root-Cause Fix Spec (8B):** In `InsectsTab.tsx:242-260`, clamp input `max={Math.max(1, col.population - 1)}` and compute `const cullQty = Math.max(0, col.population - keep);` — dispatch `onColonyOp("cull_colony", col.colony_id, null, cullQty)` only when `cullQty > 0` (showing `Will remove ${cullQty}` beside the input).

### RC08-P0-13 [8B / Cross-Crate] `talismans` `VALID_UTILITY_CONTEXTS` omits `"event"`, defaults to rejected `"shield"`, and traps active state
- **Sources merged:** `N19:P0-04`, `H19:P1-1`, `N19:P1-06` (3 -> 1)
- **Evidence:** `v2/apps/web/src/ui/windows/talismans/talisman_helpers.ts:21-31` lists 9 contexts (7 invalid) and omits `"event"`, while `TalismanArsenalTab.tsx:249,266` defaults every selector to `"shield"`. Rust `v2/crates/sim-session/src/actions/refining.rs:64` enforces `VALID_UTILITY_CONTEXTS = &["breakthrough", "event", "travel"]`, rejecting default clicks with `unknown_utility_context`. Furthermore, `views/craft_abode_workshop.rs:321-334` collapses active contexts into one `active: bool` without listing which context is active, so reopening the hall disables the wrong context (`refining_talisman.rs:484-493`) and traps `"travel"` active forever.
- **v1 Parity:** `oracle/src/ui/windows/talisman_screen.gd:3525-3526` uses `"breakthrough"`, `"event"`, `"travel"` and tracks per-context bindings.
- **Root-Cause Fix Spec (8B + `sim-api`/`sim-session`):** Replace `VALID_UTILITY_CONTEXTS` in `talisman_helpers.ts:21-31` with `["breakthrough", "event", "travel"] as const`; expose `active_contexts: Vec<String>` on `TalismanItemDto`; default selector in `TalismanArsenalTab.tsx:249,266` to `tal.active_contexts[0] ?? "breakthrough"`.

### RC08-P0-14 [8B / Cross-Crate] `refining` `MULTI_JOB_KINDS` defaults to rejected `"closed_door"` & cancel/end leaks stuck reserved talisman
- **Sources merged:** `N19:P0-05`, `H19:P1-4`, `H19:P1-9` (3 -> 1)
- **Evidence:**
  1. `v2/apps/web/src/ui/windows/refining/refining_helpers.ts:48-52` lists `["closed_door", "retreat_until_ripe", "seal_phu_bao"]` and `RefiningKilnAndNamedTab.tsx:89` defaults to `"closed_door"`. Rust `actions/refining.rs:65` & `refining_talisman.rs:527-537` reject both `"closed_door"` and `"retreat_until_ripe"` with `use_turn_verb` (`VALID_MULTI_KINDS = &["seal_phu_bao"]`).
  2. `op_cancel_sealing_job` (`refining_talisman.rs:413-427`) clears `p.sealing_job` without removing `p.extras["multi_job"]` or clearing `it.reserved = false`; `op_multi_end` (`:711-716`) removes `extras["multi_job"]` without clearing `p.sealing_job` or `it.reserved`. Because `craft_abode_workshop.rs:344-354` falls back across both fields, cancelled sealing jobs stay visible and lock the talisman permanently.
- **Root-Cause Fix Spec (8B + `sim-session`):** Restrict `MULTI_JOB_KINDS` in `refining_helpers.ts:48-52` to `["seal_phu_bao"]` (or route `closed_door`/`retreat_until_ripe` to `run_turn_verb`), and unify cancellation cleanup in `refining_talisman.rs` so both `op_cancel_sealing_job` and `op_multi_end` clear `p.sealing_job`, remove `p.extras["multi_job"]`, and set `it.reserved = Some(false)` on `target_item_id`.

### RC08-P0-15 [8B] `isAlchemyRecipe` substring collision misclassifies 24 craftable artifacts into Alchemy (`unknown_recipe`)
- **Sources merged:** `N19:P0-06` (1 -> 1)
- **Evidence:** `v2/apps/web/src/ui/windows/refining/refining_helpers.ts:98-101` checks `.includes("alch") || .includes("pill") || .includes("dan")` across `category + recipe_id + name`. Verified against live `assets/data/items_artifacts.json` and `assets/data/items_named.json["named"]`: artifact base `dang` (`Đăng`) + **23** non-unique named artifacts (`*-pendant` matching `"dan"`, etc. = **24** live items) move from Forge into Alchemy where `RefiningRecipesTab.tsx:247-250` dispatches `craft_action { action: "craft" }`, unconditionally failing with `unknown_recipe`. Meanwhile `views/craft_abode_workshop.rs:120,163,214` already emits exact categories `"alchemy"`, `"forge"`, `"named_forge"`.
- **Root-Cause Fix Spec (8B):** Replace `isAlchemyRecipe` at `refining_helpers.ts:98-101` with exact category comparison: `return rec.category.trim().toLowerCase() === "alchemy";`.

### RC08-P0-16 [8C / Cross-Crate] Sect `canLeadSect` compares localized Vietnamese labels to ASCII slugs, locking Elders & Heads out of Diplomacy & Levers
- **Sources merged:** `N20:P0-2`, `C04:P0-5`, `H20:P1-7` (3 -> 1)
- **Evidence:** `v2/crates/sim-session/src/views/character.rs:176-180` fills `CharacterView.sect_rank` with localized display titles (`"Tông Chủ"`, `"Trưởng Lão"`, `"Thái Thượng Trưởng Lão"`, `"Tông Chủ Thoái Vị"` via `sect_rank_label()`). `v2/apps/web/src/ui/windows/sect/route.tsx:120-121` checks `playerRank === "truong_lao" || playerRank === "tong_chu"`, which is **always `false`**, disabling every Diplomacy action (`SectActionDialogs.tsx:125-153`) and every Policy Lever button (`sect/route.tsx:501-515`). Moreover, `actions/sects.rs:413-419` permits `thai_thuong` and `retired_head` to pull policy levers (while restricting diplomacy to `truong_lao | tong_chu`), and `SectGreatList.tsx:157` -> `sect/route.tsx:162-174` runs season-advancing `travel` with zero confirmation or already-at-seat disable check.
- **v1 Parity:** `oracle/src/ui/windows/sect_window.gd` gates leadership controls on canonical rank IDs.
- **Root-Cause Fix Spec (8C + `sim-api`/`sim-session`):** Expose canonical `sect_rank_id: Option<String>` on `CharacterView` (or `player_rank_id` on `SectView`); in `sect/route.tsx:120-121`, split `canDiplomacy` (`tong_chu | truong_lao`) and `canPullLevers` (`tong_chu | truong_lao | thai_thuong | retired_head`) with folded fallback matching accented display strings; disable `Visit the seat` when `playerLocationId === hqPlaceId` and add armed confirmation before spending a season.

### RC08-P0-17 [8C / Cross-Crate] All 4 Sect Treasury Shop items unconditionally fail with `not_in_catalog`
- **Sources merged:** `N20:P0-3`, `H20:P0-2` (2 -> 1)
- **Evidence:** `v2/apps/web/src/ui/windows/sect/SectTreasuryShop.tsx:18-29,137-155` hardcodes 4 `SHOP_ITEMS` (`ngung_khi_thao`, `hoang_tinh_sam`, `thanh_tam_lien`, `truc_co_dan`) wired to `sect_buy_item`. Rust `v2/crates/sim-session/src/actions/sects_shop.rs:68-140` requires `item_id` to exist in `gd.sects_teaching.sects[sect_key]`. Verified directly against `assets/data/sects_teaching.json` (50 sects, 170 entries): **0 of 4** `SHOP_ITEMS` appear anywhere (`all 4 = False`), so 100% of Shop Buy clicks fail.
- **v1 Parity:** `oracle/src/ui/windows/sect_window.gd:3280` (`buy_sect_treasury_item`) serves real sect treasury stock with LT/contribution costs and rank requirements.
- **Root-Cause Fix Spec (8C + `sim-api`/`sim-session`):** Expose data-driven `treasury_shop: Vec<SectShopItemDto>` on `SectView` (with `item_id`, `name`, `cost_lt`, `cost_contrib`, `min_rank`, `stock`) backed by a canonical shop catalog accepted by `actions/sects_shop.rs`, and render it directly in `SectTreasuryShop.tsx` instead of hardcoded `SHOP_ITEMS`.

### RC08-P0-18 [8C / Cross-Crate] Market `isAtMarketHere` falsely locks all 451/501 non-HQ regional market towns as read-only
- **Sources merged:** `N20:P0-4`, `H20:P0-3` (2 -> 1)
- **Evidence:** `v2/apps/web/src/ui/windows/market/route.tsx:195-202` checks `sectQuery.data.hq_place_id === playerLocationId`. In `y200_prestate.json`, 501 places have `market: true`, of which **451 are non-HQ market towns**. Rust `v2/crates/sim-session/src/actions/economy.rs:429-456` (`resolve_market_place`) explicitly allows trading at ANY `pl.market == Some(true)` settlement whose `region_id` maps to `market_id` via `market_of_region`. UI blocks Buy, Sell, and Showcase at all 451 towns.
- **v1 Parity:** `oracle/src/ui/windows/market_window.gd` enables trade whenever the player's current place serves the viewed regional market.
- **Root-Cause Fix Spec (8C + `sim-api`/`sim-session`):** Add `is_local_market: bool` to `MarketView` computed via `resolve_market_place`'s exact `market_of_region(db, rid) == market_id` predicate, and replace `isAtMarketHere` in `market/route.tsx:195-202` with `data.is_local_market`.

### RC08-P0-19 [8C / Cross-Crate] Codex Achievements `" [unlocked]"` parser mismatch displays `0 / N` unlocked & `0.0%` progress
- **Sources merged:** `H20:P0-1`, `N20:P1-1`, `H20:P3-4` (3 -> 1)
- **Evidence:** Wave 10 `v2/crates/sim-session/src/views/lifecycle_codex.rs:90-103` emits ONLY unlocked achievement names (`a.name.clone()`, no `" [unlocked]"` suffix). `v2/apps/web/src/ui/windows/codex/CodexTabs.tsx:23-57` still demands `raw.endsWith(" [unlocked]")`, rendering every earned achievement as locked (`0 / N`, `0.0%` bar, `data-unlocked="false"`, `◇` glyph) and lacking the 50-achievement denominator (`meta_achievements.json`).
- **v1 Parity:** `oracle/src/ui/windows/codex_window.gd` shows earned count out of all 50 achievements with earned medals.
- **Root-Cause Fix Spec (8C + `sim-api`/`sim-session`):** Add `achievements_total: u32` (50) — or structured `AchievementDto { id, title, unlocked }` — to `CodexStateView`; update `CodexTabs.tsx:23-57` so bare entries in `data.achievements` parse as `unlocked: true` (still stripping `" [unlocked]"` if present for backward compatibility) and compute progress against `data.achievements_total ?? 50`.

### RC08-P0-20 [8C] 3-Browser WASM smoke `isBlockerError()` reads wrong error path & misses `overlay-perk_picker` / `simHash` settle
- **Sources merged:** `N20:P0-5`, `N20:P1-19` (2 -> 1)
- **Evidence:**
  1. `v2/apps/web/scripts/smoke_3browser_helpers.mjs:153-159` reads `reply.code ?? reply.error_code` and `reply.message` at top level, missing nested `reply.error.code` / `reply.error.message` serialized by `Reply::Error` (`WireError.ts:6-14`). `computeNativeReference` crashes on the first `event_waiting`/`mercy_waiting`/`perk_waiting`.
  2. `v2/apps/web/scripts/smoke_3browser_wasm.mjs:105-140,289-294` only queries `[data-testid="overlay-event_modal"]` (ignoring `[data-testid="overlay-perk_picker"]` + `[data-testid^="perk-offer-"]`), and when `res.modalBlocked && midHud.yearSeason !== prevYearSeason`, breaks immediately without running the `simHash` stability loop (`:142-154`).
- **Root-Cause Fix Spec (8C):** Fix `isBlockerError` in `smoke_3browser_helpers.mjs:153-159` to check `reply.error?.code ?? reply.code ?? reply.error_code` and `reply.error?.message ?? reply.message`. In `smoke_3browser_wasm.mjs`, detect & resolve both `overlay-event_modal` and `overlay-perk_picker`, and always wait for `simHash` stabilization before accepting `midHud`.

---

## P1 Root Causes

### Sub-Lane 8A — Shell, Client, HUD, Components, Widgets, Overlays & Settings (22 P1s)

- **RC08-P1-01 [8A / Wire] `executeSessionCommand` throws on domain errors & 6 modules swallow `sim_fault` (`PortRpcSession` error contract drift)**
  - *Sources:* `H18:P1-4`, `C04:P1-3`, `H17:P2-4` (3 -> 1)
  - *Evidence:* Both `wasm_worker.ts:235-248` and `sim-process.js:378-399` map `Reply::Error` and `Reply::SimFault` to `{ ok: false, error: { code, message } }`. `session_ops.ts:54` runs `if (!res.ok) throw new Error(res.error.message)`, making `reply.kind === "error"` branches dead code in `GameMenuOverlay.tsx:221,248,273,309,555`, `TitleNewGameModal.tsx:205`, and `ObserverJournalOverlay.tsx:385` — leaving `Retire Peacefully` (`:551-565`) & `Replay` (`:378-393`) with unhandled promise rejections and breaking `handleDeleteSlot`'s `not_found` OPFS cleanup! Separately, `dao_data_client.ts:378-385`, `DaoDoSeedsBenchmarkPanel.tsx:180`, `FormationBoard.tsx:125-133`, `GameMenuOverlay`, `TitleNewGameModal`, and `ObserverJournalOverlay` never handle `reply.kind === "sim_fault"`. Meanwhile `PortRpcSession.post` leaks non-union domain codes under `SimError["code"]`.
  - *Fix Spec:* In `session_ops.ts:53-55`, translate `!res.ok` into structured `WireReply` (`{ kind: "sim_fault", reason }` when `code === "sim_fault"`, else `{ kind: "error", error: { code, message } }`) rather than throwing; add a shared `assertWireReplyOk` helper handling both `error` and `sim_fault` across all 6 modules (with `catch` blocks on `Retire Peacefully` and `Replay`); widen `SimError` in `bridge-types` with optional `domainCode?: string` (or keep transport vs domain replies cleanly typed).

- **RC08-P1-02 [8A] `useView` permanently wedges in `isLoading: true` on RPC transport timeout**
  - *Sources:* `N17:P1-4` (1 -> 1)
  - *Evidence:* `port_protocol.ts:476-481` settles timed-out requests with `{ code: "aborted", message: "... timed out ..." }`, and `use_view.ts:206-208` returns early on `reply.error.code === "aborted"` without checking `flight.controller.signal.aborted`, leaving `isLoading: true` forever.
  - *Fix Spec:* Guard `use_view.ts:206` with `if (reply.error.code === "aborted" && flight.controller.signal.aborted) return;` (and optionally emit `"timeout"` or distinct error detail in `port_protocol.ts:479`) so real timeouts call `setBoundedError(exactKey, reply.error); emitChange();`.

- **RC08-P1-03 [8A / Desktop Wire] Transport command-gating drift across `wasm_worker.ts`, `session_ops.ts`, and `sim-process.js`**
  - *Sources:* `N17:P1-12`, `H17:P2-5`, `C04:P1-5` (3 -> 1)
  - *Evidence:* `wasm_worker.ts:119-124` and `session_ops.ts:58-62` omit `"rollback_divine_checkpoint"` from `WORLD_REPLACE_COMMANDS`/`replacedWorld`; `wasm_worker.ts:201-213` omits `NON_SIM_UI_COMMANDS` exemption during `activeRun` and returns `{ reply }` instead of `{ replyBytes }` when `req["rawBytes"] === true`. Conversely, `sim-process.js:17-28,368-440` omits `"load_from_slot"` from `WORLD_REPLACE_COMMANDS`, omits `"attempt_ascension"` from `SEASON_ADVANCE_COMMANDS`, and fails to mark `worldDirtySinceAutosave = true` on non-tick mutating commands.
  - *Fix Spec:* Align all three sets identically (`WORLD_REPLACE_COMMANDS` = `new_game`, `import_godot_json`, `load_ttd2`, `load_from_slot`, `rollback_divine_checkpoint`; `NON_SIM_UI_COMMANDS` exempted in WASM; `rawBytes` busy reply encoded as `replyBytes`; `sim-process.js` adds `load_from_slot`, `attempt_ascension`, and marks dirty on all non-readonly/non-UI mutations).

- **RC08-P1-04 [8A / Desktop Wire] Desktop crash-recovery dead-end (`ttd:sim-crashed` dropped by preload & unemitted on 2nd crash)**
  - *Sources:* `C04:P1-4` (1 -> 1)
  - *Evidence:* `v2/apps/desktop/src/main/index.ts:262-269,308` emits `ttd:sim-crashed` only when `pendingRestartDelivery !== null` (never on a 2nd crash when `simRestartCount >= MAX_SIM_RESTARTS`), and `v2/apps/desktop/src/preload/index.ts:1-104` registers zero listener for `ttd:sim-crashed`.
  - *Fix Spec:* Emit `ttd:sim-crashed` on any non-zero unexpected exit when not restarting; expose `onSimCrashed(cb)` in `preload/index.ts`; wire fatal crash banner/modal in `ElectronGameClient` / `use_world_session.ts`.

- **RC08-P1-05 [8A] `use_world_session.ts` unserialized `postCommand` race & single-slot `pendingFrontendRef` overwrite**
  - *Sources:* `C04:P1-7` (1 -> 1)
  - *Evidence:* `use_world_session.ts:340-358` does not serialize `postCommand` via `busyRef` (allowing concurrent mutations during season ticks and leaving `observerRunning` active after `replacedWorld`), and `:386` overwrites `pendingFrontendRef` wholesale, dropping earlier queued UI preference updates.
  - *Fix Spec:* Extract a compact mutation queue helper (`session_ops.ts`, keeping `use_world_session.ts <= 576` LOC) that serializes `postCommand`, merges `FrontendBlock` field patches instead of clobbering, and clears `observerRunning` on `worldResetNonce` change in `App.tsx`.

- **RC08-P1-06 [8A] `data-colorblind` & `data-reduced-motion` scoped inside `<main>`, missing all windows/overlays/tooltips/rail**
  - *Sources:* `N17:P1-5` (1 -> 1)
  - *Evidence:* `App.tsx:335-344` mounts `<ShellWindowHosts>` as the **parent** of `<main data-colorblind=... data-reduced-motion=...>`. All side panels, full screens, overlays, rail, and `<WindowTooltipPortal />` render outside `<main>` (`ShellWindowHosts.tsx:241-491`), so `rosewood.css:173,190` overrides never apply to any of them.
  - *Fix Spec:* Sync `document.documentElement.dataset.colorblind = settings.colorblind ? "true" : "false"` and `document.documentElement.dataset.reducedMotion = settings.reduced_motion ? "true" : "false"` inside `App.tsx`'s settings effect (`:105-120`).

- **RC08-P1-07 [8A] Shell hotkey lock gaps: `F1` unlocked in `fight`/`auction`/`tribulation`/Z7/lens, Fight `Esc`/Back chrome divergence & Observer hotkey bypass**
  - *Sources:* `N17:P1-6`, `H17:P2-2`, `N17:P1-7`, `N17:P1-10` (4 -> 1)
  - *Evidence:*
    1. `isFullScreenLocked` (`full_screen_host.ts:289`) & `use_shell_hotkeys.ts:218-235` fail to lock `F1` during `fight`, `auction`, `tribulation`, `hasZ7Overlay`, or `lensMenuOpen`, pass hardcoded `wikiOpened: true` before verifying Wiki loaded (v1 `FP-18`), and ignore active `OnboardingHintBanner` `wikiTarget` (`map_screen.gd:14123`).
    2. `ShellWindowHosts.tsx:381-418` shows `← Back to map` and `Wiki (F1)` during live Fight, while `use_shell_hotkeys.ts:109-110,149` jumps straight to Settings instead of letting `FightScreen` unwind LogDrawer -> Breakdown -> Formation tab -> ended close (`oracle/src/ui/fight/fight_screen.gd:4228-4239`).
    3. `use_shell_hotkeys.ts:262-304` does not block `OBSERVER_Z2_HIDDEN_KINDS` (`character`, `inventory`, `relationships`, `quests`, `dao_do`, `abode`) when `observerMode` is true.
  - *Fix Spec:* Lock `"auction"`, `"tribulation"`, live `"fight"`, and post-death `"succession"` in `isFullScreenLocked` / `FULL_SCREEN_LOCKED_KINDS`; block `F1` on `isFullScreenLocked || hasZ7Overlay || lensMenuOpen`; await Wiki load before `suspend_for_wiki`; hide Back/Wiki chrome during active non-ended Fight and allow `FightScreen` internal Esc unwind hook; filter `SHELL_WINDOW_HOTKEYS` by `OBSERVER_Z2_HIDDEN_KINDS` when `observerMode` is true.

- **RC08-P1-08 [8A] Window navigation & history integrity: stale `subjectByKind` on Back/Forward, hidden drawer behind `FullScreenHost`, and duplicate `App.tsx` inline routers**
  - *Sources:* `N18:P1-1`, `H17:P2-3`, `H17:P1-5`, `H17:P1-6` (4 -> 1)
  - *Evidence:*
    1. `window_runtime.ts:500-547` writes `subjectByKind`/`sectionByKind` even when `sharedNavHandler` is bound, and Back/Forward never clears them, so stepping Back to player Character (`subject: ""`) after inspecting an NPC keeps returning the NPC's ID.
    2. Pushing a non-wiki panel while an unlocked `FullScreenHost` (`zIndex: 45`) is open renders the drawer invisibly behind it (`zIndex: 40`) (`shell_nav_effects.ts:198-212`).
    3. `App.tsx:312-316,550-557,574-575,587-588` bypass `navigateToWindow`/`routeNav` (skipping lock guards, `place:` prefix, wiki-suspend, and localized titles).
  - *Fix Spec:* When `sharedNavHandler !== null`, clear (don't write) `subjectByKind`/`sectionByKind` in `navigateToWindow` and clear on `back`/`forward`/`close`; close/prompt unlocked `FullScreenHost` when navigating to a non-wiki panel; delegate `App.tsx`'s `onOpenWindow`, `handleOpenCharacter`, and `TooltipLayer` Wiki callbacks directly to `navigateToWindow`.

- **RC08-P1-09 [8A] `places_panel` registered as `zLayer: "modal"` breaks `places_open` Esc priority & text-input blur-first**
  - *Sources:* `N17:P1-9` (1 -> 1)
  - *Evidence:* `overlay_registry.ts:52` registers `places_panel` with `zLayer: "modal"`, causing `modalOpen = true` in `use_shell_hotkeys.ts:89,108`, making `outcome === "places"` (`:193-195`) dead code and closing the entire Places Atlas on `Esc` instead of blurring its search input first (`esc_router.gd`).
  - *Fix Spec:* Add `zLayer: "places"` in `overlay_registry.ts` (or exclude `"places_panel"` from `hasModalOverlay` in `use_shell_hotkeys.ts:89,108`) so `routeEsc` evaluates `text_input_active` -> `tooltip` -> `places`.

- **RC08-P1-10 [8A] `PlacesPanelOverlay` province-switch revert, remote `Explore` bug, wrong Great Project art & stale `allProvinces`**
  - *Sources:* `N18:P1-8`, `N18:P1-9`, `N18:P2-6` (3 -> 1)
  - *Evidence:*
    1. `PlacesPanelOverlay.tsx:128-134,190-195`: `prev.startsWith("v")` is always `false`, leaving old `resolvedPlaceId` (`l1` in `v1`), so the sync effect immediately reverts `selectedProvId` back to `"v1"`.
    2. `PlacesPanelOverlay.tsx:215-225,393` dispatches `explore` with remote `place_id`, which Rust (`turn_verbs.rs:94-103`) ignores, spending a season exploring the player's current location.
    3. `PlacesPanelOverlay.tsx:439-443` passes `data.great_project_id` (`"l42"`) + hardcoded stage `1` to `resolveGreatProjectArt`, always showing `tu_linh_dai_tran_s1.png`; `allProvinces` effect (`:105-126`) has `[]` deps and stays stale across world/locale changes.
  - *Fix Spec:* Reset `setResolvedPlaceId("")` whenever `clean.startsWith("v") && clean !== selectedProvId`; disable `Explore` unless `player.location_id === data.place_id` (and enforce in `host_commands.rs`); match `data.great_project_id` against `provDetailQuery.data?.great_projects` for `(gp.kind, gp.stage)`; add `lang` and `revision`/world-reset trigger to `allProvinces`.

- **RC08-P1-11 [8A] `TurnControls` exposes 3 target-requiring focus verbs that unconditionally fail (`target_id: null`)**
  - *Sources:* `N17:P1-2` (1 -> 1)
  - *Evidence:* `hud_format.ts:28-30` & `TurnControls.tsx:176-180` list `"travel"`, `"draw_talisman"`, and `"retreat_until_ripe"` in `[data-testid="select-turn-focus"]`, while `App.tsx:245-248` passes `target_id: null`, which `host_commands.rs:370-415` always rejects (`invalid_place`, `unknown_talisman`, `unknown_recipe`).
  - *Fix Spec:* Restrict `TURN_FOCUS_OPTIONS` in the parameterless HUD dropdown to target-free verbs (`cultivate`, `closed_door`, `explore`, `mission` — matching v1 `turn_controller.gd`), or supply inline target pickers.

- **RC08-P1-12 [8A] `TopHudBar` & `PlayerPortraitDock` omit Observer Mode / post-death hiding**
  - *Sources:* `N17:P1-11`, `N17:P2-6` (2 -> 1)
  - *Evidence:* Unlike v1 `map_screen.gd:15198,20210` (hiding `_z1_boxes` & portrait dock in Observer Mode and post-death Succession), `TopHudBar.tsx:170-255` renders stale `summary.player_balance` + `"Awaiting world"` + 0% bar during live Observer Mode, and `PlayerPortraitDock.tsx:66-68` checks only `player === null` (risking overlap with `ObserverSpotlightStrip`) and falls back to `/assets/icons/ui/win_character.png` instead of explicit missing-art placeholder (`MEMORY.md`).
  - *Fix Spec:* Pass `observerMode` and `hideVitals` (post-death Succession) into `TopHudBar` and `PlayerPortraitDock`; hide mortal vitals & portrait dock when `observerMode || hideVitals || (worldLoaded && player === null)`; use `<PlaceholderArt>` / clear missing-art fallback when `showImg === false`.

- **RC08-P1-13 [8A] Tooltip hover loading on map, Escape unwind of unlocked tooltips, and missing `.po`/loading localization**
  - *Sources:* `N18:P1-3`, `N18:P1-4`, `H18:P1-8` (3 -> 1)
  - *Evidence:*
    1. `App.tsx:167-180` (`onProvinceHover`) never calls `loadTooltip(key)` or `setTooltipAnchor({ x: ev.screenX, y: ev.screenY })`, so uncached provinces never show hover tooltips and cached ones reuse stale click coordinates.
    2. `use_shell_hotkeys.ts:146,156` checks only `isLocked()`, so `Esc` closes an entire modal or side drawer instead of unwinding an open unlocked hover tooltip.
    3. 8 keys (`ui.tooltip.{character,sect,province,place,market}_record`, `ui.tooltip.{unavailable,no_extra_details}`, `ui.settings.title`) are missing from `assets/l10n/ui/{en,vi,zh_CN}.po`, 2 more (`ui.common.{close,filter}`) are missing from `zh_CN.po`, and `shared_session.ts:50` hardcodes `subtitle: "Loading..."`.
  - *Fix Spec:* Mirror `WindowTooltipPortal.tsx:120-141` in `App.tsx:167-180` (update anchor when unlocked, provide localized `makePlaceholderTip(key, l10n)`, trigger `loadTooltip`); unwind open (not just locked) tooltips first in `use_shell_hotkeys.ts:146,156`; backfill missing `.po` keys (following `l10n` rules for `zh_CN.po`) and localize `makePlaceholderTip`.

- **RC08-P1-14 [8A] `GameMenuOverlay` audio mixer snaps back, drops concurrent edits within 150ms, and discards pending patch on unmount**
  - *Sources:* `N18:P1-6`, `H18:P1-3` (2 -> 1)
  - *Evidence:* `GameMenuOverlay.tsx:313-324,417-434` binds range sliders directly to `settingsQuery.data` (no optimistic state), replaces `audioTimerRef` with single-field `emptySettingsPatch(overrides)` (dropping earlier bus/mute edits within 150ms), and calls `clearTimeout` on unmount without flushing.
  - *Fix Spec:* Keep local optimistic audio state + a `pendingAudioPatchRef` merged via `mergeSettingsPatch`, dispatch the merged patch on timer fire, and flush any pending patch on unmount (extracting `GameMenuAudioStrip` if needed to keep `GameMenuOverlay.tsx <= 582` LOC).

- **RC08-P1-15 [8A] `SettingsModal` `tooltip_depth_max` allows `1..8` (vs Rust `1..5`) & retains stale `filterFolded` on reopen**
  - *Sources:* `N18:P1-7`, `H18:P1-1`, `N18:P2-9`, `H18:P1-2` (4 -> 1)
  - *Evidence:* `SettingsModal.tsx:419` sets `max={8}` while `v2/crates/sim-api/src/settings.rs:144-146` clamps `1..=5` (ADR-0005). `SettingsModal.tsx:177-186` returns `null` when `!open` without clearing `filterFolded`, so reopening renders a blank `<UncontrolledTextInput>` while old filter hides unmatched sections.
  - *Fix Spec:* Change `max={8}` -> `max={5}` at `SettingsModal.tsx:419` and add `useEffect(() => { if (!open) setFilterFolded(""); }, [open]);`.

- **RC08-P1-16 [8A / Cross-Crate] Storyteller presets broken in `TitleNewGameModal` & `ObserverJournalOverlay`, and Spectator Replay flow broken end-to-end**
  - *Sources:* `N18:P1-2`, `N18:P1-11`, `H18:P1-5`, `N18:P1-10` (4 -> 1)
  - *Evidence:*
    1. `v2/crates/sim-session/src/views/lifecycle.rs:171-189` reads `d.observer_mode.presets` (auto-pause presets `story`/`quiet`/`everything` with no names/summaries) instead of `storyteller_rules`, collapsing `TitleNewGameModal.tsx:157-160` to one raw `"story"` card.
    2. `actions/observer.rs:112-140` (`set_storyteller_rules`) never writes `ctx.db.world.w_storyteller_rules` (used by `ticker/mod.rs:424-426`), and `ObserverJournalOverlay.tsx:261-267` prints a stale notice.
    3. `ObserverJournalOverlay.tsx:384` calls `navigateToWindow("fight", id)` without `"playback"` (so `FightScreen.tsx:128-140` ignores `id`), while `actions/observer.rs:84-94` (`observer_pin_replay`) checks `w_world_ledgers["replays"]` and `lifecycle.rs:265-277` (`replay_spectator_fight`) checks `practice_fights`/`last_fight`.
  - *Fix Spec:* *(Cross-crate)* Build `storyteller_presets` in `views/lifecycle.rs:171-189` from `storyteller_rules`, set `w_storyteller_rules = Some(storyteller_rules_for_preset(preset))` in `actions/observer.rs:112-140`, and unify replay lookup across `practice_fights`, `last_fight`, and `w_world_ledgers["replays"]`. *(8A)* Enrich/fallback presets in `TitleNewGameModal.tsx` when `< 2` valid host presets; pass `"playback"` at `ObserverJournalOverlay.tsx:384`; remove stale notice at `:261-267`.

- **RC08-P1-17 [8A] `HudOverlaysMount` auto-open modal doesn't pause `observerRunning`, desyncs auto-pause prefs, drops `onSpectate`, and breaks `Follow` / fallen spotlights**
  - *Sources:* `C04:P1-8`, `N18:P2-5`, `H18:P2-4` (3 -> 1)
  - *Evidence:* `HudOverlaysMount.tsx:115-186,314-490` (599 LOC — **1 line below cap!**):
    - Blocking `pending_modal` arrival opens modal without calling `onSetObserverRunning(false)` and never resets `lastAutoOpenedSigRef` on close.
    - `spoilerSafe`/`pausePreset` initialize to `false`/`"story"` instead of hydrating from `summary.frontend.observer_auto_pause` (`spoiler_safe_duels: true` default), `SeasonPauseBanner.onToggleSpoilerSafe` doesn't persist, and failed `update_frontend` doesn't roll back.
    - `onSpectate` is omitted; `spotlightEntries` hardcodes `alive: true` even when `w.detail === "fallen"`; `onFollow` never pans map (`jumpToProvinceTile`); `arcs`/`memorials` hardcoded `[]`; `onboardingHint` uses `localStorage` rather than settings.
  - *Fix Spec:* Extract observer projection/persistence helpers into `hud_overlays_helpers.ts` (bringing `HudOverlaysMount.tsx` well below 540 LOC), pause `observerRunning` on blocking modal arrival, hydrate/persist/rollback `spoilerSafe` & `pausePreset` from `summary.frontend.observer_auto_pause`, wire `onSpectate` -> `replay_spectator_fight` + `navigateToWindow("fight", id, "playback")`, set `alive: w.detail !== "fallen"`, and pan map on `onFollow`.

- **RC08-P1-18 [8A] `EventDialogueModal` omits `"perk_picker"` from blocking card guards, allowing mandatory perk offers to be dismissed**
  - *Sources:* `N18:P1-14` (1 -> 1)
  - *Evidence:* `EventDialogueModal.tsx:221-225` omits `"perk_picker"` from `isBlockingCard`, and `use_shell_hotkeys.ts:118-123` omits `[data-testid="event-payload-perk"]` from `cardBlocking`, allowing `×`/backdrop/`Esc` dismissal while leaving `perk_waiting` blocked in `host_commands.rs:314`.
  - *Fix Spec:* Add `|| activePayload.kind === "perk_picker"` at `EventDialogueModal.tsx:225` and `[data-testid="event-payload-perk"]` at `use_shell_hotkeys.ts:121`.

- **RC08-P1-19 [8A] `MapContextMenu` ignores clicked `placeId` for Open Market, silently drops pins at cap (12), leaks native menu, and omits province seat / traveler actions**
  - *Sources:* `N18:P1-13`, `H18:P1-6`, `N18:P2-4`, `H18:P2-9` (4 -> 1)
  - *Evidence:*
    1. `MapContextMenu.tsx:74,324` computes `marketTarget = sectId ? "mk:"+sectId : ""` ignoring `placeId` (`l*`), even though `views/world_market.rs:32-62` resolves `l*` directly to regional market + town showcase; Open Market stays enabled on wilderness/water tiles.
    2. `handlePinOutliner` (`:108-137`) slices `[...existing, pinId].slice(0, UI_OUTLINER_PINS_MAX)` silently discarding new pins past 12 while reporting success, skips `outliner_pins_structured`, and never flips label to `"Unpin from Outliner"`.
    3. Card `onContextMenu` (`:252`) omits `ev.preventDefault()` (opening browser context menu), backdrop right-click closes instead of reopening at new cursor (v1 `map_context_menu.gd:63,261`), off-pin right-click leaves `placeId = ""` instead of resolving province `seat_place_id`, and `ctx.traveler` is ignored.
  - *Fix Spec:* Set `marketTarget = placeId.startsWith("l") ? placeId : sectId.startsWith("s") ? "mk:"+sectId : ""` and disable when no market exists; guard `existing.length >= UI_OUTLINER_PINS_MAX` with refusal notice, sync `outliner_pins_structured`, toggle pin label; add `ev.preventDefault()`, resolve `seat_place_id` from `MapSnapshot.places`, and add traveler inspect/watch action.

- **RC08-P1-20 [8A / Cross-Crate] `GodModeDrawer` `advance_realm` hint causes accidental demotions + `bless_bloodline`, `pickerMode`, button & validation mismatches**
  - *Sources:* `N18:P1-12`, `N18:P2-7`, `H18:P2-6` (3 -> 1)
  - *Evidence:* `god_mode_catalog.ts:144-145` says `amount = realms` (implies delta), while Rust `ops_npc.rs:235-237` uses absolute `target_realm` (`0..4`), so entering `1` demotes Realm 3–4 cultivators to Foundation! Also: `bless_bloodline` omits `needsText: true` (drops `lineage_name`); `GodModeDrawer.tsx:241` hardcodes `pickerMode = "companion"`; `Rollback`/`Sandbox` buttons ignore `has_divine_checkpoint`/`sandbox_enabled`; `targetId` ignores `subject` prop changes; `trigger_event`/`trigger_tribulation` hints omit player-target rules; `ops_world.rs:407` validates `mult > 0` before checking `reset = args.flag` on `shift_land_qi`.
  - *Fix Spec:* Clarify `advance_realm` hint (`"Target realm 0–4; blank = +1"`) or treat positive `amount` as delta in `ops_npc.rs`; add `needsText: true` to `bless_bloodline`; honor `pickerMode`/`secondaryPickerMode`; disable Rollback/Sandbox appropriately; sync `targetId` from `subject`; check `reset` before validating `mult` in `ops_world.rs:407`.

- **RC08-P1-21 [8A] `HistoricalChartCanvas` plots series in array-index space vs Era bands in linear year space**
  - *Sources:* `N18:P1-5` (1 -> 1)
  - *Evidence:* `HistoricalChartCanvas.tsx:240-258` uses `xForIdx(i)` (index-linear) for lines/buckets/ticks while Era bands use `(era.startYear - minY) / yearSpan` (year-linear), misaligning mixed 5-year/1-year histories (`oracle/src/ui/widgets/historical_chart_canvas.gd`).
  - *Fix Spec:* Unify X projection on `xForYear(y)` across series lines, markers, 5-year bucket widths (`resolutions[i] * plotW / yearSpan`), hover hit-testing, and X ticks.

- **RC08-P1-22 [8A + 8B] `CharacterPortraitFrame` & `CompanionMaterialPicker` omit realm-frame inner aperture clipping**
  - *Sources:* `H18:P1-7` (1 -> 1)
  - *Evidence:* All 5 `frame_portrait_realm_0..4.png` (`320x426`) have transparent outer corners (`alpha = 0`) and shrinking inner apertures down to `top = 0.171` (73 px) on Realm 4. Both `CharacterPortraitFrame.tsx:41-99` (also `opacity: 0.9` + rectangular border/bg) and `CompanionMaterialPicker.tsx:346-367` (`objectFit: "fill"`) bleed rectangular portrait corners behind ornate crowns/wings, diverging from v1 `oracle/src/ui/windows/illustrated.gd:36-42,344-415`.
  - *Fix Spec:* Export shared `REALM_FRAME_APERTURES` (`[0.066,0.047,0.931,0.948]` .. `[0.097,0.171,0.900,0.901]`) from `portrait_resolver.ts`, clip portrait strictly inside the inset aperture wrapper with no outer rectangular border/bg behind the frame, set frame `opacity: 1` and `objectFit: "contain"`.

---

### Sub-Lane 8B — Cultivation, Combat & Craft Windows (10 P1s)

- **RC08-P1-23 [8B / Cross-Crate] `FormationBoard` `"save"` lay mode rejected, `player_owns_art` rejects valid pool arts, & prep talismans unhydrated/unwired**
  - *Sources:* `N19:P1-01`, `H19:P1-2`, `N19:P1-02`, `N19:P1-03`, `H19:P2-8`, `C04:P2-8` (6 -> 1)
  - *Evidence:*
    1. `FormationBoard.tsx:16,222` sends `lay_mode: "save"`, rejected by `actions/observer.rs:219-231` (`invalid_lay_mode`).
    2. `actions/observer.rs:146-175` (`player_owns_art`) omits equipped-artifact, Dao Way, and template-backed technique arts populated by `views/fight_compile_extra.rs:483-568`, causing `art_not_owned`/`art_not_in_pool`.
    3. `FormationBoard.tsx:100-103,209-210,476-507` lists all talismans (incl. `phu_bao` rejected by `observer.rs:488-558`), never hydrates `offensePrep`/`defensePrep` (not on `FormationBoardView`), overwrites `FightScreen` mini-board on preset switch (`onBoardUpdated`), and `fight_compile*.rs` never reads saved prep talismans.
  - *Fix Spec:* *(8B)* Replace `"save"` with `"off"` in `LAY_MODES`; filter prep dropdowns by `use_kind` (`prep_offense`/`prep_defense`), hydrate from `FormationBoardView`, and only call `onBoardUpdated` for `"default"` preset (or pass preset tag). *(Cross-crate)* Reuse `collect_character_art_pool_ids` inside `actions/observer.rs:146-175`; expose `offense_talisman`/`defense_talisman` on `FormationBoardView` and `use_kind` on `TalismanItemDto`; wire prep talismans into `fight_compile*.rs`.

- **RC08-P1-24 [8B] `FightScreen` omits `{ isTribulation }` audio context & `"Practice Duel"` executes two duels discarding the first**
  - *Sources:* `H19:P1-11`, `N19:P1-18`, `H19:P2-9` (3 -> 1)
  - *Evidence:*
    1. `FightScreen.tsx:180,185` omits `{ isTribulation }` on `createLiveCombatSfxMixer` (preventing `TRIBULATION_TRANSITION_STEMS` preloading at `audio_runtime.ts:401`) and omits `inTribulation` on `updateAudioShellContext`.
    2. `CharacterInteractTab.tsx:140-147,199-203` executes `run_practice_fight` with `computeDuelSeed(d)` and navigates to `("fight", person_id, "fight")`, where `FightScreen.tsx:133-136` matches `/^p\d+$/i` and immediately runs a **second** `run_practice_fight` with hardcoded seed `"20261223"`, throwing away the first fight.
  - *Fix Spec:* Derive `isTribulation` from loaded playback (`fight_id` / boss / `"tribulation_strike"` rows) and pass `{ isTribulation }` to `createLiveCombatSfxMixer` + `updateAudioShellContext({ inFight: true, inTribulation })`. In `CharacterInteractTab.tsx:201`, navigate to `("fight", "", "playback")` to play the already-run duel (or navigate directly without pre-running and generate a non-constant seed in `FightScreen.tsx:135`).

- **RC08-P1-25 [8B] `DaoDo` `WayPanel` omits 4 of 10 Way categories (79/301 Ways) & mounts no-op `<TooltipLayer>` without `l10n`**
  - *Sources:* `N19:P1-20`, `H18:P1-9` (2 -> 1)
  - *Evidence:* `WayPanel.tsx:31` hardcodes 6 categories, omitting `companion` (16), `craft` (16), `soul` (29), and `defense` (18) present in `assets/data/dao.json` (79 of 301 Ways unfilterable). `DaoDoScreen.tsx:584-589` passes `() => {}` for `onPointerLevelChange`/`onPressWord`/`onLevelClick` and omits `l10n`, breaking tooltip locking, nested links, and localization.
  - *Fix Spec:* Add `"companion"`, `"craft"`, `"soul"`, `"defense"` (or derive sorted categories from `waysCatalog`) in `WayPanel.tsx:31`; wire real `TooltipLayer` handlers + `l10n={getWindowL10n()}` in `DaoDoScreen.tsx:584-589` (extracting tooltip helper if needed to stay `<= 600` LOC).

- **RC08-P1-26 [8B / Cross-Crate] `TribulationScreen` blocks `Phá Cảnh Phù` on auto-select, lacks lethal confirm & pill filter, and backend hardcodes `boss_id`/`replay_fight_id`/realm 0–1 fallback**
  - *Sources:* `N19:P1-04`, `H19:P1-7`, `N19:P2-09`, `N19:P1-05`, `H19:P1-8`, `C04:P3-7` (6 -> 1)
  - *Evidence:*
    1. `tribulation/route.tsx:168-169,388-395` forces `effectiveUseTalisman = false` and disables the checkbox whenever `"Auto-select best pill"` (`effectivePillId === ""`) is selected, contradicting `turn_cult.rs:253-318` and v1 `tribulation_screen.gd:67`.
    2. Clicking `Attempt Breakthrough`/`Attempt Ascension` fires immediately with no v1 lethal confirmation gate (`tribulation_screen.gd`); `pillQuery` (`:92`) lists all 200 arbitrary pills instead of breakthrough pills; `Attempt Breakthrough` stays enabled at `current_realm_index >= 4`; Peaceful Retirement at Lv 110 is missing.
    3. `views/lifecycle.rs:332-433` falls back to `ket_dan_to_nguyen_anh` for realms 0–1 (`cur_realm < 2`), hardcodes `boss_id: None` & `replay_fight_id: None`, uses heuristic `survival_estimate` instead of `breakthrough_chance`, and `route.tsx:130,148` plays `tribulation_start`/`tribulation_pass` on minor breakthroughs.
  - *Fix Spec:* *(8B — extract `TribulationPrepControls.tsx` to keep `tribulation/route.tsx <= 586` LOC)* Remove `effectivePillId.length > 0` gate on `Phá Cảnh Phù`; add armed two-step lethal confirmation; filter `ownedPills` to breakthrough pill templates; disable `Attempt Breakthrough` at realm `>= 4` and surface `Retire Peacefully` at Lv 110; play `breakthrough_success` when `strike_waves === 0`. *(Cross-crate)* Return `strike_waves: 0` for non-tribulation realms 0–1, populate `boss_id`/`replay_fight_id` post-attempt, and compute real `breakthrough_chance` in `views/lifecycle.rs`.

- **RC08-P1-27 [8B] `TalismanDrawCanvas` enables inscribing locked/Phù Bảo patterns & plays success VFX/SFX on failed draws**
  - *Sources:* `N19:P1-07`, `H19:P2-12` (2 -> 1)
  - *Evidence:* `TalismanDrawCanvas.tsx:307-325` omits `!activePattern.known || activePattern.is_phu_bao` from `disabled`, and `talismans/route.tsx:102-119` plays `seal_glow` + `sfx_talisman_brush_seal` unconditionally because `window_runtime.ts:391` turns `Reply::SeasonReport` into `{ ok: true, message: "Updated" }` even when the draw fails (`turn_verbs.rs:437`).
  - *Fix Spec:* Disable `btn-talisman-inscribe` when `!activePattern.known || activePattern.is_phu_bao`, note 1-season cost, and inspect `SeasonReport` result (or structured draw outcome) to play `refusal` on failed inscription.

- **RC08-P1-28 [8B / Cross-Crate] `Refining` retains consumed `selectedMaterials` (`invalid_material`) & `"Nurture"` aliases to `op_attune_natal`**
  - *Sources:* `N19:P1-08`, `H19:P2-11`, `N19:P1-09` (3 -> 1)
  - *Evidence:* `refining/route.tsx:75,159,323-358` never prunes consumed IDs from `selectedMaterials` after forge/upgrade (repeat clicks fail with `invalid_material`) and renders raw `humanizeSlug(mid)` (`"I123 ✕"`). `RefiningItemsTab.tsx:197,214-224` sends `op: "nurture"`, which `actions/refining.rs:121` aliases to `op_attune_natal` (failing with `already_natal` or overwriting natal bond).
  - *Fix Spec:* *(8B)* Clear/intersect `selectedMaterials` against live inventory on successful ops and render real item names & template icons. *(Cross-crate)* Implement real `op_nurture_artifact` in `actions/refining.rs` (or hide `"Nurture"` until backed).

- **RC08-P1-29 [8B / Cross-Crate] `Beasts` dormant colony `Deploy` no-ops & `feed_item_ids` lists non-core items**
  - *Sources:* `N19:P1-10`, `N19:P1-11` (2 -> 1)
  - *Evidence:* `actions/abode_beasts.rs:144-164` (`set_colony_deploy`) leaves `mode = "dormant"` & `dormant = true` untouched while `views/craft_abode.rs:556-567` forces `deployed = false` whenever dormant, so clicking `Deploy` returns `ok` while staying undeployed. `views/craft_abode.rs:584-605` puts `material`/`pill`/`herb` into `feed_item_ids`, which `actions/beasts_colonies.rs:400-405` rejects (`Only beast cores can be fed`).
  - *Fix Spec:* *(Cross-crate)* Clear `dormant = false` and set `mode = "combat"` when `set_colony_deploy` turns `on == true` in `abode_beasts.rs:154-160`; restrict `feed_item_ids` in `views/craft_abode.rs:596-600` to `beast_core`/`core`. *(8B)* Guard `BeastsTab` / `InsectsTab` labels for dormant state cleanly.

- **RC08-P1-30 [8B / Cross-Crate] `Abode` blocks Lv.2–5 work upgrades, omits standalone `Harvest`, ignores `plot_index` on `plant`, and mis-links home place to `"provinces"`**
  - *Sources:* `N19:P1-12`, `H19:P1-6`, `N19:P1-14`, `H19:P1-5`, `N19:P1-13` (5 -> 1)
  - *Evidence:*
    1. `AbodeWorksSection.tsx:161-193` sets `disabled={busyCmd || work.built}`, blocking Lv.2–5 upgrades even though Rust (`abode_beasts.rs:482`, `beasts_colonies.rs:500`, `views/craft_abode.rs:202,255`) already supports them and computes `cur_lv + 1` cost.
    2. `AbodePlotsSection.tsx:336-356` only exposes `harvest_and_replant` (aborting with `insufficient_stones` when player has 0 seeds & low LT); `economy_craft.rs:355` `handle_plant_herb` ignores `plot_index` and caps at `grade * 2` vs `views/craft_abode.rs:76` `field_plots`.
    3. `abode/route.tsx:457-462` renders `<EntityLink entityKey={data.place_id} targetKind="provinces" />` for a `PlaceId` (`l*`).
  - *Fix Spec:* *(Cross-crate)* Expose `level` and `max_level` on `AbodeWorkDto`; honor `plot_index` and unify plot cap with `field_plots` in `economy_craft.rs:355`. *(8B)* Enable upgrade button in `AbodeWorksSection.tsx` while `level < max_level`; add standalone `"Harvest"` (`craft_action: harvest`) button in `AbodePlotsSection.tsx`; change `abode/route.tsx:460` `targetKind="places"` with `label={data.place_name}`.

- **RC08-P1-31 [8B] `Inventory` drops valid Manuals/Materials via substring filter, misclassifies artifacts/axes (`"dan"`/`"pill"`/`"phu"`), and hardcodes `use_item { target_id: null }`**
  - *Sources:* `N19:P1-15`, `N19:P1-16`, `N19:P1-17` (3 -> 1)
  - *Evidence:* `inventory_helpers.ts:34-49` sends `queryCategory: "manual" | "material"` to `views/character.rs:247` (`it.kind.contains`), hiding `cong_phap`/`blueprint`/`pattern`/`diagram`/`ore`/`beast_core`/`special`. Lines `:129-149` substring-match `"dan"`, `"pill"`, `"phu"`, putting `dang`/pendant/pillar artifacts & `yeu_dan` cores in Pills and showing broken `"Slot Talisman"` on `phu` axes. `inventory/route.tsx:149` hardcodes `target_id: null`, breaking `targeted_purity`, `abode_vein_core`, `dao_glimpse_slip`, and `unseal_item` treasures (`turn_cult_treasures.rs:208,351,452`, v1 `inventory_window.gd:100`).
  - *Fix Spec:* Set `queryCategory: null` for `"manual"`/`"material"` and classify strictly by exact `item.kind` allowlists (+ `item.is_phu_bao`) in `inventory_helpers.ts`; add an inline target selector (element/Way/sealed-item picker) in `InventoryDetailPane` for target-requiring treasures.

- **RC08-P1-32 [8B] `Character` `"Co-Reside (Đạo Lữ)"` lacks `dao_lu` proposal verb & cannot toggle `enable: false`**
  - *Sources:* `N19:P1-19` (1 -> 1)
  - *Evidence:* `CharacterInteractTab.tsx:157-165` only sends `co_reside_dao_lu { enable: true }`, which `actions/story_life.rs:15-47` rejects with `not_dao_lu` unless `interact_npc { verb: "dao_lu" }` (`verb_effects.rs:146-175`) was used first, and provides no way to pass `enable: false` to separate.
  - *Fix Spec:* Add `"Seek Dao Companion"` (`interact_npc { verb: "dao_lu" }`) to `INTERACT_VERBS` and toggle `co_reside_dao_lu` `enable` based on live co-residence state.

---

### Sub-Lane 8C — World, Economy, Social & Reference Windows + Smoke (15 P1s)

- **RC08-P1-33 [8C / Cross-Crate] `ItemCardDto` omits `reserved`, `consigned`, `is_phu_bao` & unpaginated `limit: 500` inventory truncates 7 windows**
  - *Sources:* `H20:P1-4`, `H20:P2-1`, `C04:P2-9` (3 -> 1)
  - *Evidence:* `v2/crates/sim-api/src/view_character.rs:158-193` omits `reserved`, `consigned`, and `is_phu_bao` (`y200_prestate.json` has 74 consigned items and 3 `is_phu_bao: true` items with `kind: "talisman"`). Consequently `auction/route.tsx:138`, `MarketSellTab.tsx:45`, `MarketShadowDeskTab.tsx:70,118`, and `succession/route.tsx:149` expose locked/untransferable items and guess Phù Bảo via string heuristics. Furthermore, 7 windows fetch unpaginated `limit: 500`, truncating large inventories (`inventory`, `market`, `auction`, `refining`, `talismans`, `succession`, `beasts`).
  - *Fix Spec:* *(Cross-crate)* Add `reserved: bool`, `consigned: bool`, `is_phu_bao: bool`, `is_natal: bool` to `ItemCardDto` and optional server filters (`equipped_only`, `sellable_only`, `consignable_only`, `transferable_only`) to `ViewReq::Inventory`. *(8C + 8B)* Filter all 4 consumers against real DTO flags with explicit lock badges, and paginate/filter past 500 items.

- **RC08-P1-34 [8C / Cross-Crate] `Market` stock units, cargo capacity, sell quotes, Shadow Desk remote/hub gating, and unconditional Auction nav**
  - *Sources:* `H20:P1-2`, `H20:P1-3`, `N20:P1-10`, `N20:P1-11`, `H20:P1-5`, `N20:P1-9`, `H20:P2-2` (7 -> 1)
  - *Evidence:*
    1. `views/world_market.rs:256-267` emits class-wide LT pool (`4625.26`) as `stock` for every herb in `herb1`; `MarketDetailPane.tsx:56,118` treats it as unit count.
    2. `market_helpers.ts:19,152` hardcodes `30` carry cap and `0.5 wt` vs Rust `market_eval.rs:206-248` (`storage_capacity_by_rarity`, v1 `market_window.gd:999`).
    3. `MarketSellTab.tsx:76-78` quotes 100% `value_lt` instead of Formula G (`0.54x–0.60x` finished / `0.90x` bulk, `market_ops.rs:362-372`).
    4. `MarketShadowDeskTab` ignores `isAtMarketHere` (stays open when browsing remote markets), `market/route.tsx:137` omits `extras.black_market_hub` (`y200_prestate.json` lacks flags on `l42`/`l35`/`l1064`), hardcodes `0.72` fence rate, and omits live `shadow_lots`.
    5. `MarketNetworkTabs.tsx:286-292` navigates to Auction House even when `auction_enter` fails, swallowing the error; Pavilion `Collect Claim Box` (`:66`) lacks a count gate.
  - *Fix Spec:* *(Cross-crate)* Emit real unit `stock` / `max_buy_qty`, `cargo_weight`, `cargo_capacity`, `claim_box_count`, `has_shadow_desk`, `shadow_fence_mult`, and live `shadow_lots` on `MarketView`; hydrate `black_market_hub` from `economy.json` onto `l42`/`l35`/`l1064`. *(8C)* Use server cargo/stock/quote/shadow fields; gate Shadow Desk on `has_shadow_desk && isAtMarketHere`; return `Promise<boolean>` from `onRunAction` and navigate only on `ok === true` (plus separate `View` button).

- **RC08-P1-35 [8C / Cross-Crate] `Auction` global claim-box venue mismatch, premature `"live"` lot 0, settled `Enter`/`Leave`, raw `leader_id`, stale bid input & Watch/Consign gaps**
  - *Sources:* `N20:P1-12`, `N20:P1-13`, `H20:P1-10`, `H20:P2-3` (4 -> 1)
  - *Evidence:*
    1. `views/craft_abode.rs:527-540` counts `claim_box_count` globally across all venues, but `auction/route.tsx:196-204` sends `auction_id: activeAuctionId`, failing with `wrong_place`/`claim_box_empty` for claims at other venues; `:118` regex-sniffs English `/collected\s+0\b/i`.
    2. `views/craft_abode.rs:348-404` flags lot 0 `"live"` on open sessions with empty `live_state`, enabling Bid/Proxy/Jump/Pass before entering (`AuctionLiveStage.tsx:163`), and `auction/route.tsx:277-305` leaves `Enter`/`Leave` active on `settled` sessions.
    3. `AuctionLiveStage.tsx:157-340` prints raw `lot.leader_id` (`p####`), keeps stale low bid amounts after price rises, and exposes non-toggleable per-lot `Watch` for whole-session `watch_auction`; `AuctionConsignBar.tsx:78-95` lacks non-fungible T2+ filter, reserve clamp `[fee, 10*v_app]`, and `status === "announced"` gate.
  - *Fix Spec:* *(Cross-crate)* Expose `player_entered: bool`, `leader_name: Option<String>`, per-place `claim_boxes`, and require `live_state.active` for `"live"` lot status in `views/craft_abode.rs`; allow toggling `watch_auction`. *(8C)* Pass `auction_id: null` (or venue-specific claim button), clamp `bidVal = Math.max(edited ?? 0, defaultBid)`, disable `Enter`/`Leave` when `settled`, render `leader_name`, and clamp/gate Consign.

- **RC08-P1-36 [8C / Cross-Crate] `Barter` omits `WARM_MIN_ATTITUDE = 10` & under-offer gates, leaks raw `p####` peer IDs (`limit: 100`), mixes fallback attitude, and lacks Boot / Tier-1 preview**
  - *Sources:* `N20:P1-14`, `H20:P1-11`, `H20:P2-5` (3 -> 1)
  - *Evidence:* `barter/route.tsx:69-343` enables `Commit Barter` at `partner_attitude < 10` (`barter.rs:21,129` rejects `attitude_too_low`), when `giveSum < takeSum`, on 0-for-N, or when `!isHostActivePartner`; `peersQuery` `limit: 100` leaves colocated peers outside top-100 as raw `"p3412"`; remote mismatch shows requested name beside fallback colocated NPC's portrait/attitude; `autoBalance` fails silently on shortfall; `barter_commit` hardcodes 0 Spirit-Stone Boot and `barter_tier1` gives zero item/price preview.
  - *Fix Spec:* *(Cross-crate)* Add `peers: Vec<PeerSummaryDto>` (with `person_id`, `name`, `age`, `realm_index`), `partner_age`, `partner_realm_index`, `tier1_preview`, and `player_boot`/`npc_boot` on `BarterDetailView` / `Command::BarterCommit`. *(8C)* Gate `Commit Barter` on `isHostActivePartner && partner_attitude >= 10 && giveIds.length > 0 && takeIds.length > 0 && giveSum + playerBoot >= takeSum + npcBoot`; hide fallback attitude on mismatch; report `autoBalance` shortfall.

- **RC08-P1-37 [8C / Cross-Crate] `Provinces` wrong `Fund Work` preconditions, remote `Explore`, hardcoded `"v1"`, fabricated place metrics & intact `Repair`**
  - *Sources:* `N20:P1-3`, `N20:P1-4`, `N20:P1-5`, `H20:P1-8`, `H20:P1-9`, `N20:P2-3` (6 -> 1)
  - *Evidence:* `provinces/route.tsx:69,85-96,148,252-323` & `ProvincePlacesTab.tsx:48-63` & `ProvinceWorksTab.tsx:96,194-219`:
    - `canFundBuilding` falsely requires colocation while omitting Elder/Head rank and `playerSectId === data.owner_sect_id` (`abode_beasts.rs:582-657`).
    - `Explore` spends a season at `player.location_id` instead of the viewed remote province; Travel/Explore run unconfirmed with no `playerLoc === pl.id` disable.
    - Hardcodes `"v1"` with no `ViewReq::ProvinceList` selector and prints raw `v# · r#`.
    - Fabricates `is_famous: density >= 2.2`, `resident_count: pop / places.length`, and `great_project_id: great_projects[0]?.id`; keeps `Repair` enabled on intact Great Projects (`not_damaged`) and omits `toggle_great_project_access` / custom fund amount / balance guard.
  - *Fix Spec:* *(Cross-crate)* Add `is_famous`, `resident_count`, `region_name` to `ProvinceDetailView`/`ProvincePlaceDto`. *(8C)* Default empty `subject` to player's current province + add `ProvinceList` selector; compute `canFundBuilding` from folded Elder/Head rank + sect ownership; disable remote `Explore` & already-here `Travel` + confirm season-spending actions; disable `Repair` when `standing_state === "intact"`, add custom LT input & `toggle_great_project_access`.

- **RC08-P1-38 [8C / Cross-Crate] `Quests` remote board `Accept` (`quest_not_found`), global `ask_work` fallback, silent 50-offer cap & targetless `Locate`**
  - *Sources:* `N20:P1-6`, `N20:P1-7`, `N20:P1-8`, `H20:P1-14`, `H20:P2-7` (5 -> 1)
  - *Evidence:* `views/story.rs:52-66` returns offers from all boards globally and `QuestCards.tsx:274` leaves remote offers `Accept`-able (`actions/story.rs:479` rejects with `quest_not_found`); `quests/route.tsx:325` silently slices `board_offers.slice(0, 50)`; `quests/route.tsx:76-92` falls back to non-colocated global top-60 NPCs for `ask_work` (`service.rs:220` rejects); `QuestCards.tsx:144,183-189,252` opens `provinces` (`"v1"`) with no target ID, prints raw `S{deadline_season}`, and collides `offer_id` across boards.
  - *Fix Spec:* *(Cross-crate)* Add `board_name` on offers, `target_place_id`/`target_province_id` on `QuestSummaryDto`, and `location_id` filter on `ViewReq::CharacterFinder` (or colocated issuers on `QuestsStateView`). *(8C)* Separate local vs remote board offers (Travel button on remote), disable `Ask for Work` when no colocated NPC exists, paginate/show overflow past 50 offers, pass target ID in `Locate`, format deadline as `Y{year} {season}`, and key by `${board_id}:${offer_id}`.

- **RC08-P1-39 [8C / Cross-Crate] `Relationships` `debt_lt` unit bug, `rival` positive sign bug, raw `person_id`, dropped soft ties & 4 missing v1 actions**
  - *Sources:* `C04:P1-2`, `H20:P1-1`, `N20:P1-18` (3 -> 1)
  - *Evidence:*
    1. `views/story.rs:312` divides dimensionless `debt_s` (`0..10_000`) by `100.0` into `debt_lt`, which `TieCard.tsx:64,161` renders via `formatLt()` as Linh Thach currency (v1 `relationships_window.gd:1596` renders favour strength).
    2. `views/story.rs:287-299` only negates `"enmity"`, emitting `"rival"` (`ties_cfg.rs:51` `-10.0`) as positive jade-green `+30`.
    3. `relationships/route.tsx:102` displays raw `data.person_id`; `TieCard.tsx:45-55,199-231` drops non-friend soft ties from every category tab and omits `co_reside_dao_lu`, `call_sworn_sibling_help`, `dispatch_disciple_errand`, and `adopt_disciple`.
  - *Fix Spec:* *(Cross-crate)* Negate `soft_strength` for `soft_kind == "rival"`, add `person_name` to `RelationshipsView`, and rename/split `debt_strength` (`0..100`) vs actual LT debt. *(8C)* Display favour strength without `formatLt`, render `person_name` in header, add `Soft / Debts` tab, and wire the 4 contextual v1 relationship commands on matching tie cards.

- **RC08-P1-40 [8C / Cross-Crate] `Wiki` deep-link `_`/`-` rewrite breaks slug lookup, capture `F1` ignores modals, and startup fires 13 full-corpus RPCs**
  - *Sources:* `N20:P1-2`, `H20:P2-11`, `N20:P2-4`, `C04:P2-3` (4 -> 1)
  - *Evidence:* `wiki/route.tsx:154-165` runs `.replace(/[_-]+/g, " ")` while `text_norm::fold` (`text_norm.rs:517`) preserves `_` and `-`, breaking deep-links for snake_case traits/effects/items, `zh_CN` glossary terms, and numeric `dao_node/42`. `wiki/route.tsx:80-125` attaches a capture `F1` handler that closes Wiki underneath open modals, fires 13 parallel `wiki_index` calls (~205k entry scans) just to sum `total`, and splits 9 variant elements under `"Terms"` instead of `"Elements"`.
  - *Fix Spec:* Query `wiki_index` with exact `initialSubject` first (falling back to space-normalized text only if empty); move `F1` close into `use_shell_hotkeys.ts` (respecting modals/modifiers); replace 13 parallel RPCs with one `{ query: null, category: null, offset: 0, limit: 1 }` call (`res.total` is exact grand total); align variant element/tie glossary categories in `views/story.rs:580-615`.

- **RC08-P1-41 [8C / Cross-Crate] `Character Finder` Watch wipes loaded pages, `watchedOnly` misses past row 500, dead `useLoadedSortView = true`, and stale `sectOptionsRef`**
  - *Sources:* `N20:P1-15`, `H20:P1-13`, `H20:P3-6` (3 -> 1)
  - *Evidence:* `character_finder/route.tsx:78,94,128-205`: `toggleWatch` bumps global `revision` -> mutates `filterKey` -> clears `rowsRef` back to page 0; `watchedOnly` only scans loaded 500 rows; `useLoadedSortView = true` makes lazy `slotIndices` dead code even though Rust `observer_god.rs:66-73` already sorts globally by rating DESC; `sectOptionsRef` harvests only loaded rows and never clears on world reset.
  - *Fix Spec:* *(Cross-crate)* Add `watched_only` and `sort_by` fields to `ViewReq::CharacterFinder` (plus a sect list view). *(8C)* Decouple watchlist updates from `rowsRef` wipe, re-enable lazy `slotIndices` for default rating sort, hydrate `sectOptions` from complete sect list, and clear caches on world reset.

- **RC08-P1-42 [8C / Cross-Crate] `Rankings` 500-row cap, scrambled rank/medals on re-sorted tabs, 6-sect cap & unbacked stubs leaking English**
  - *Sources:* `N20:P1-16`, `H20:P2-9` (2 -> 1)
  - *Evidence:* `rankings/route.tsx:86-170,310-346` hardcodes `offset: 0, limit: 500` with no pagination or server search; `sects`/`talents` client re-sorts keep global combat `row.rank` & `#1/#2/#3` medals out of order; `sectSummary` sums only top-500 rows and slices to 6 (hiding Great Sect #7); `wealth`/`renown`/`beasts` are stubs interpolating raw English `${ladderTab}` in Vietnamese.
  - *Fix Spec:* *(Cross-crate)* Support `offset`, `query`, and ladder modes on `ViewReq::Rankings`. *(8C)* Add pagination, display ladder-specific index on re-sorted tabs (with combat rank as secondary badge), show all 7+ sects in `sectSummary`, and hide or implement unbacked tabs with clean localized labels.

- **RC08-P1-43 [8C / Cross-Crate] `News` prints raw `p####` entity chips, client-side sub-category filters desync totals/pagination & search doesn't reset offset**
  - *Sources:* `N20:P1-17`, `H20:P2-8` (2 -> 1)
  - *Evidence:* `news/route.tsx:62-84,147-153,214-265` renders `<EntityLink label={eid} />` (`"p5267"`), filters `sects`/`cast`/`eras` client-side on 1 page while showing unfiltered `data.total`, and never resets `offset` to `0` on search change. Meanwhile `y200_prestate.json` leaves 2,793/2,796 events with `kind: None` -> `"world"` in `views/story.rs:102-110`.
  - *Fix Spec:* *(Cross-crate)* Support category groups & search query in `ViewReq::NewsFeed`, expose `entity_labels` (or rely on `text_markup` links), and classify untyped Y200 events cleanly. *(8C)* Drop raw `eid` chips when `text_markup` already embeds `[[id|Name]]` (or display resolved labels) and call `setOffset(0)` on search/category change.

- **RC08-P1-44 [8C] `Sect` Great Sects stale hydration dep (`member_count`), `"Places ›"` mis-nav, branch-hall join block, `Ally` at war & Scripture/rank gaps**
  - *Sources:* `H20:P1-6`, `N20:P2-2`, `H20:P2-4` (3 -> 1)
  - *Evidence:* `sect/route.tsx:97` re-fetches 7 Great Sects only on `[query.data?.member_count]` (stale across seasons); `:536` `"Places ›"` opens `provinces` (`v1`) instead of `"places"`; `:138-142` `atSectSeat` ignores branch halls (`pl.hall_of`); `SectActionDialogs.tsx:125` leaves `Ally` enabled while `isAtWar`; `sect_helpers.ts:242-259` hardcodes Vietnamese ranks/alignments in EN/`zh_CN` and `sect/route.tsx:180` compares `rankLabel === "Tông Chủ"`; `SectTreasuryShop.tsx:95-121` hides contribution/rank/realm/skill costs and uses raw `humanizeSlug`; 6 v1/Rust sect actions (`atone_sect_expulsion`, `challenge_sect_head`, `claim_sect_succession`, `use_sect_lever_vassal`, `use_sect_lever_petition_thien_xu`, `buy_sect_starter_companion`) are unexposed.
  - *Fix Spec:* Key Great Sects hydration on `revision` (reusing `query.data` for active sect); route `"Places ›"` to `navigateToWindow("places", hqPlaceId ?? "")`; disable `Ally` during war/existing alliance; localize `formatSectRank`/`formatAlignment` via `trSect` and compare canonical slugs; show costs/requirements in `SectTreasuryShop`; surface missing sect actions cleanly (`sect/route.tsx` is 549 LOC — put new actions in `SectActionDialogs.tsx` / `SectTreasuryShop.tsx`).

- **RC08-P1-45 [8C / Cross-Crate] `Succession` omits Karma balance & per-heir cost, mismatches `retire_peacefully` gate, and uses non-canonical `"Spirit Severing"` / `"Sever"`**
  - *Sources:* `H20:P1-12`, `N20:P2-7`, `H20:P2-12` (3 -> 1)
  - *Evidence:* `actions/story_life.rs:184-220` blocks `succeed_life` with `insufficient_karma`, yet `SuccessionDetailView` and `succession/route.tsx` show zero Karma balance or per-heir `karma_cost` (v1 `succession_screen.gd:156-171`). `succession/route.tsx:345-346` gates `Retire Peacefully` on `peak_realm_index < 4` vs `lifecycle.rs:167` (`realm < 4`) and `world_misc.rs:146` (`realm >= 4 && level >= 110`). Also `succession/route.tsx:346`, `rankings/route.tsx:68`, and `character_finder/route.tsx:50` say `"Spirit Severing"` / `"Sever"` instead of canonical `"Deity Transformation"` / `"Deity"`.
  - *Fix Spec:* *(Cross-crate)* Expose `karma_total: i32`, `can_retire_peacefully: bool`, and `HeirCandidateDto.karma_cost: i32` on `SuccessionDetailView` and align the two backend retire handlers. *(8C)* Render Karma KPI + per-heir cost badge (disabling `Pass Mantle` when `karma_total < heir.karma_cost`), gate Retire on `can_retire_peacefully`, and replace `"Spirit Severing"`/`"Sever"` across all 3 files.

- **RC08-P1-46 [8C / Cross-Crate] `World Legends` (`Wars`/`Relics`/`.take(40)`) & `Economy` (`Sects`/static mismatched `TRADE_GOODS_CATALOG`/`.take(30)`/`Arbitrage`) stubs**
  - *Sources:* `N20:P1-20`, `H20:P2-6`, `H20:P2-10`, `N20:P2-8` (4 -> 1)
  - *Evidence:*
    - `WorldLegendsTabs.tsx:35-112,228-259`: `Wars` duplicates `great_powers` with zero war/treaty rows; `Relics` is a permanent empty notice; `Ledger` sums living/fallen over `.take(40)` (`observer_god.rs:156`).
    - `EconomySubTabs.tsx:38-286` & `economy_helpers.ts:44-67`: `EconomySectsTab` renders 0 sect treasuries; `TRADE_GOODS_CATALOG` hardcodes 28/53 goods with tier mismatches vs `market_helpers.ts` (`hoang_tinh_sam`, `han_suong_lien`, `huyen_thiet`, `yeu_dan`, `yeu_vuong_cot`, etc.) and drops the clicked good on `navigateToWindow("market", "")`; `EconomyArbitrageTab` ignores `pool_balance_lt` liquidity and lacks clickable market links; `EconomyAuctionsTab` rows aren't clickable; `craft_abode_extra.rs:144` truncates `spreads` at `.take(30)`.
  - *Fix Spec:* *(Cross-crate)* Expose live `wars`, `relics`, `legends_total`/`fallen_legends_total` on `WorldLegendsView`, and sect treasuries + live continental goods + untruncated `spreads` on `EconomyDetailView`. *(8C)* Unify `TRADE_GOODS_CATALOG` tiers with `assets/data/items_*.json` & `market_helpers.ts`, pass clicked good/market/auction IDs on navigation, and display liquidity badges in `EconomyArbitrageTab`.

- **RC08-P1-47 [8A + 8B + 8C] All 24 window routes ignore `WindowRouteProps.locked` & 6 route `hotkey` declarations collide with `SHELL_WINDOW_HOTKEYS`**
  - *Sources:* `N20:P1-21`, `C04:P1-9`, `N20:P2-1` (3 -> 1)
  - *Evidence:* Verified across all 24 `v2/apps/web/src/ui/windows/*/route.tsx` files: `0 / 24` inspect `locked` (`ShellWindowHosts.tsx:314,396`), allowing concurrent mutations while a season tick is busy. Six routes declare conflicting `hotkey` strings (`barter: "v"`, `character_finder: "k"`, `provinces: "p"`, `rankings: "r"`, `relationships: "l"`, `world_legends: "w"`) vs `SHELL_WINDOW_HOTKEYS` (`shell_host_helpers.ts:89-109`), and v2 binds `t -> dao_do` / `y -> talismans` vs v1 `map_screen.gd:9174` (`t -> talismans`).
  - *Fix Spec:* *(8A)* In `ShellWindowHosts.tsx:396`, pass `locked={busy}` (separate from `isFullScreenLocked` so post-death Succession buttons remain interactive!) and derive all route `hotkey` badges from one canonical table in `shell_host_helpers.ts` (reconciling `T`/`Y` against v1). *(8B + 8C)* Destructure `locked` in every mutating route and disable mutating buttons when `busy || locked`; align all 6 conflicting `route.tsx` `hotkey` fields.

---

## P2 Root Causes

- **RC08-P2-01 [8A] `wasm_worker.ts` double-parses 20–40 MiB JSON, bumps `revision` on read-only commands, and coerces invalid `steps`** (`N17:P2-1`, `H17:P3-4`)
  - *Fix Spec:* Port `sim-process.js:141`'s 512-byte prefix peek into `readEnvelopeMeta` (`wasm_worker.ts:163`), skip `revision += 1` for `READ_ONLY_COMMANDS` (`:231,256`), and return `invalid_command` for non-positive/non-integer `rawSteps` (`:319-320`).

- **RC08-P2-02 [8A] `use_view.ts` stale `retryState` / unscoped global caches & `use_world_session.ts` crash world-loss flag** (`N17:P2-2`, `N17:P2-3`)
  - *Fix Spec:* Key `retryState` by `${fetchEpoch}::${exactKey}` and scope caches via `WeakMap<ViewClient, ClientCache>` in `use_view.ts`; call `markSharedWorldLoaded(false)` inside `!info.worldRestored` at `use_world_session.ts:242`.

- **RC08-P2-03 [8A] `rosewood.css` colorblind WCAG AA failures & opaque rarity ribbon gradient occluding `rarity_ribbon_mask.png`** (`N17:P2-7`, `H18:P2-10`, `N18:P3-6`, `H17:P3-7`)
  - *Evidence:* `#d55e00` (`2.69–3.06:1`) and `#0072b2` (`3.61–4.11:1`) fail WCAG AA `4.5:1` on parchment (`#efe4cb`/`#e5d6b6`), vs v1 `rosewood_theme.gd:83-112` (`#8F3500` `5.46–6.21:1`, `#1B5A8C` `5.06–5.76:1`, `--ttd-delta-pos-bg: #d2e2ef`, `--ttd-rarity-1: #1b5a8c`). `ItemCardView.tsx:173` & `PerkPickerOverlay.tsx:267` stack an opaque gradient over `RARITY_RIBBON_URL`, and `kit_ornaments.css:168` omits `fill` on `border-image-slice: 8 20 8 20`.
  - *Fix Spec:* Align `rosewood.css:173-187` to v1 `rosewood_theme.gd:83-112`; add `fill` + `border-image-width` in `kit_ornaments.css:168`; layer semi-transparent tint (or `borderLeft: 3px solid ${borderVar}` + subtle text shadow) so `rarity_ribbon_mask.png` renders visibly with accessible contrast.

- **RC08-P2-04 [8A + 8B + 8C / Cross-Crate] Systemic `zh_CN` & `en_PSEUDO` localization gaps across HUD, Shell, 55 UI files & `world_market.rs`** (`N17:P2-8`, `H17:P2-8`, `N17:P2-9`, `N20:P2-9`, `C04:P2-5`, `H20:P2-13`, `C04:P2-4`, `C04:P2-2`, `N17:P3-2`, `H17:P3-2`)
  - *Fix Spec:*
    - *(8A)* Localize `SeasonPauseBanner`, `OnboardingHintBanner`, `AlertRow`, `ShellWindowHosts` chrome, and `ProvinceLedgerPanel`; add all 16 panel titles to `FULL_SCREEN_TITLES` (`shell_host_helpers.ts`); use `opt.labelZh` directly in `TurnControls.tsx:129,178` (`"游历"` not `"前往"`); support `PSEUDO_LOCALE` (`pseudoTransform`) in `ui_text.ts`, `hud_format.ts`, and `toWireLocale` (`shared_session.ts:242`).
    - *(8B)* Pass active UI locale (not hardcoded `"en"`) in `fight/game_data_loader.ts:88,108,125` and preserve `"en_PSEUDO"` in `dao_data_client.ts:281`.
    - *(8C + Cross-crate)* Add the 60 missing 8C dictionary keys (and backfill remaining 2-arg `uiText()` strings into `zh_ui_dict_{a,b}.ts` / `.po`); thread `locale` into `views/world_market.rs:150-191,354-396` so market/class labels localize properly.

- **RC08-P2-05 [8A] HUD polish: `ToastStack` FIFO stagger/dedup, `TopHudBar` two-tier lifespan & load SFX, `SeasonPauseBanner` reset, error banner overlap** (`N17:P2-4`, `N17:P2-5`, `H17:P2-7`, `H17:P2-9`)
  - *Fix Spec:* Display `ToastStack` FIFO with consecutive dedup & 250ms stagger (`oracle/src/ui/hud/toast_stack.gd`); style `life.severity === "warn"` with `var(--ttd-amber-wood)` and reset `prevTurnRef` on `worldResetNonce` in `TopHudBar.tsx:159,209`; reset `docked`/`tab`/`overflowOpen`/`revealedIds` in `SeasonPauseBanner.tsx:169` on payload key change; position `hud-error` below `AlertRow`/`ObserverClockBar` (or merge into `AlertRow`).

- **RC08-P2-06 [8A] `TooltipLayer` `timedOutKeys` poison / measured height / lock ring / Wiki dismiss, 11 native `title=` attributes, `place:` subject strip & keyboard `fromScrollY`** (`N18:P2-1`, `H18:P2-2`, `H18:P2-1`, `N18:P2-2`, `H17:P2-10`)
  - *Fix Spec:* Clear `topKey` from `timedOutKeys` on resolve/close, clamp measured card `getBoundingClientRect().height` + scrollable body `maxHeight` at 720p, add v1 `LockProgressRing` (honoring `reducedMotion`), call `tooltipChainRef.current.closeAll(); bumpTooltip();` on Wiki click in `App.tsx:578-593`; replace the 11 native `title=` attrs (`BuildPreflightStrip`, `ItemCardView`, `PlaceholderArt`, `LineageTreeCanvas`, `EventDialogueModal`, `GodModeDrawer`, `MapContextMenu`, `TooltipLayer:152`) with custom tooltip/ARIA; strip `/^place:/i` from `cleanSubject` in `shell_nav_effects.ts:177` & normalize `/^l\d+$/i` in `window_runtime.ts:538`; save `fromScrollY` on `Alt+ArrowLeft/Right` (`use_shell_hotkeys.ts:96`).

- **RC08-P2-07 [8A] `GameMenuOverlay` armed overwrite/delete confirmation, `handleDeleteSlot` refetch, server-slot ghosting, byte-size parity & `retire_peacefully` close** (`N18:P2-10`, `H18:P2-3`)
  - *Fix Spec:* Add two-step `confirmAction` for Overwrite & Delete; call `query.refetch()` in `handleDeleteSlot`; filter/badge server-only slots lacking local OPFS bytes so Load doesn't hit `host_storage_required`; display consistent compressed TTD2 byte length; close `GameMenuOverlay` cleanly on `retire_peacefully` success.

- **RC08-P2-08 [8A] `EventDialogueModal` & `PerkPickerOverlay`: `1`–`9` hotkeys, blocking Game Menu escape hatch, mercy portrait & seal crop** (`N18:P2-8`, `H18:P2-7`)
  - *Fix Spec:* Add scoped `1`–`9` choice selection (`oracle/src/ui/centre_window.gd:335-363`) and a compact `"Menu"` button opening `game_menu` on blocking cards (`perk_picker_overlay.gd:483`); pass real `age`/`realm_index` on `PendingModalPayload::Mercy` (or look up character); render square seals (`seal_thien_dao`, `seal_vermilion`, `badge_memorial_tablet`) with `objectFit: "contain"` (no circle crop); key choices by `resolveWireChoiceId(ch.choice_id, idx)`; surface outcome summary before dismissing when available.

- **RC08-P2-09 [8A] `SettingsModal` internal ID leak/a11y/busy, `ObserverJournalOverlay` `"lt"` filter, `CompanionMaterialPicker` payload sync & `FocusComparison` null confirm** (`H18:P2-8`, `N18:P2-11`, `N18:P2-13`, `H18:P2-11`)
  - *Fix Spec:* Rename `"Tooltips (ADR-0005)"` -> `"Nested Tooltips"`, add `disabled={busy}` and `aria-pressed`/`data-testid` on lock buttons in `SettingsModal.tsx`; change `low.includes("lt")` -> `/\blt\b/i.test(line)` at `ObserverJournalOverlay.tsx:122`; sync `mode`/`category` from `payload` via `useEffect` in `CompanionMaterialPicker.tsx:104`; disable `FocusComparison` Confirm when `selectedSide === null`.

- **RC08-P2-10 [8A] Canvas widgets (`HistoricalChartCanvas` scale/hover/swatch/a11y/orphan & `LineageTreeCanvas` drag/pan clamp)** (`N18:P2-3`, `H18:P2-5`, `N18:P3-2`, `N18:P2-12`)
  - *Fix Spec:* In `HistoricalChartCanvas.tsx`, draw enlarged hover marker at `hoverIdx` unconditionally, seed `maxV = tv` (supporting sub-1.0 & negative series), wrap bare `--ttd-*` in `var(...)` for DOM swatches, cap 1-point bucket width, remove `Math.max(240, w)` squish, flip hover tooltip away from cursor, add visible `:focus-visible` outline, and update stale comments in `economy/route.tsx:6` & `world_legends/route.tsx:4`. In `LineageTreeCanvas.tsx:241-260`, remove `onPointerLeave` drag cancellation, call `releasePointerCapture` on up/cancel, and scale pan clamp by `Math.max(1, zoom)`.

- **RC08-P2-11 [8B] `DaoDo` subject inspection, Way camera auto-frame, `MasteryPopover` null unlock, `WayGlimpseModal` icons/close, `SideTreePanel` free-rank label, benchmark leaks & WebGL `mountMap()` race** (`N19:P2-01`, `N19:P2-02`, `N19:P2-03`, `H19:P2-1`, `N19:P2-04`, `H19:P2-4`, `H19:P2-5`, `N19:P2-05`, `H19:P2-3`, `H19:P2-6`)
  - *Fix Spec:* Pass `props.subject || null` into `fetchDaoState` (read-only for non-player); only pass `autoFrame = true` when `activeWay?.way_id` changes; fix `MasteryPopover.tsx:39` (`slot === null || ...`) + `Escape` close; map Way categories to category emblems (not `resolveElementIcon`), match `"K"`, and only close `WayGlimpseModal` on success; check actual free mastery ranks in `SideTreePanel.tsx:314`; consume returned `FightPlayback` directly (eliminating 24 extra RPCs), rotate opponents, set `benchCancelRef.current = true` on unmount, add `Escape` inline cancel + Way/SideTree/Mastery SFX; guard `window.__ttdMapControls?.mountMap()` in both `DaoDoScreen.tsx:284` and `FightScreen.tsx:172` so it only remounts when no other full-screen WebGL scene took ownership.

- **RC08-P2-12 [8B / 8C] `FightScreen` spectator `" (You)"` mislabeling, hook deps & brittle DOM `.click()` / English ack-scraping** (`N19:P2-12`, `H19:P2-7`, `C04:P2-7`)
  - *Fix Spec:* Compare `playback.side_a_id` against player ID before labeling `" (You)"` / `"you won"` or attaching player `formationView` (`FightVitalsHeader.tsx:94`, `fight_dashboard_data.ts:369`, `FightScreen.tsx:145,424`); add `applyPlayback` and `playSfxIfUnmuted` to hook deps (`FightScreen.tsx:314,365`); replace DOM `.click()` with `closeActiveFullScreen()` (`RC08-P0-05`) and move outcome detection (`tribulation`, `refining`, `auction`, `dao_do`) onto structured wire fields where exposed.

- **RC08-P2-13 [8B / Cross-Crate] Craft/Workshop icons (`item_id` fallback), 0-based `T0` display, dropped `extra_key` inscription, locked Craft & missing `seal_phu_bao` trigger** (`N19:P2-06`, `N19:P2-07`, `N19:P2-08`, `H19:P2-10`)
  - *Fix Spec:* Expose `template_id` / `base_id` on `TalismanItemDto` & `RefiningItemDto` for `resolveTalismanIcon` / `resolveItemIcon`; disable `Slot` in `TalismanArsenalTab.tsx:125` at 0 owned and add a `"Seal Phù Bảo"` button in `talismans/route.tsx`; normalize `RefiningItemsTab.tsx:153` tier display (`T1..T5`); disable Craft on `!rec.known` in `RefiningRecipesTab.tsx:247`; mark known blueprints in `RefiningKilnAndNamedTab.tsx:138`; forward `extra_key` custom name in `actions/refining.rs:78-79`.

- **RC08-P2-14 [8B / Cross-Crate] `Inventory` extra slot & strip selection, `Abode` Retreat plot pick & `abode_herbs` fallback, `Beasts` reorder/breed UI, `Character` duplicate `talk`, `Tribulation` preflight/seals** (`N19:P2-10`, `N19:P2-11`, `H19:P2-13`, `N19:P2-14`, `H19:P2-14`, `N19:P2-13`, `H19:P2-15`, `N19:P3-03`)
  - *Fix Spec:* Fall back to `equippedQuery.data?.items` for `selectedItem` & add `"Equip in Extra Slot"` (`slot: "extra"`) in `inventory/route.tsx:102,120`; pick minimum `seasons_left` plot for `retreatTargetId`, show Retreat whenever `unripePlots.length > 0`, and honor chosen `herb_id` in `abode_herbs.rs:148`; wire `reorder_colony` + `set_colony_breed_target` in `InsectsTab.tsx` and remove ephemeral local `orderShift` in `BeastsTab.tsx` (or persist); rebind `"Discuss Dao"` to a distinct authored verb (not `"talk"` -> `"greet"`) in `CharacterInteractTab.tsx:73`; derive defense-talisman preflight badge from inventory, hide wave seals when `strike_waves === 0`, and add amber `0.45..0.7` KPI color in `tribulation/route.tsx`.

- **RC08-P2-15 [8C] `Codex` artwork leak on `"Undiscovered Secret"` / stale `selectedEntry` & `Market` dead `auctionQuery` / hardcoded `(T0–T3)`** (`N20:P2-5`, `N20:P2-6`)
  - *Fix Spec:* Render `badge_lock_brass.png` for `isUnknown` entries and derive `preview` from `filteredEntries` in `codex/route.tsx:58,240,265`; delete unused `auctionQuery` at `market/route.tsx:119,158` and derive min/max tier from live listings at `:282`.

- **RC08-P2-16 [8C] `smoke_3browser_*` cold-spawn overhead per season/blocker & loose JSON filename count** (`N20:P2-10`, `H20:P2-14`, `H20:P3-5`)
  - *Fix Spec:* Reuse a single long-lived `spawn(simCliPath, ["post"])` line-delimited session in `smoke_3browser_helpers.mjs:238-256` (avoiding repeated 25 MiB re-parses and 180s timeouts); assert `coreFileNames.every((f) => coreDataFiles.has(f))` at `smoke_3browser_wasm.mjs:336`; handle `life_over` and tribulation modals cleanly in `tryResolveBlockingEventModal`.

---

## P3 Root Causes

- **RC08-P3-01 [8A] Unlocalized `aria-label` / hotkey `title`s & minor HUD a11y** (`N17:P3-3`, `H17:P3-6`, `H18:P3-3`): Localize `aria-label="Dismiss notification"`, `"Campaign World HUD"`, `"Reset camera"`, `"Dismiss"`, `"Close"` across HUD/overlays; fix `Outliner` `(O)` title consistency; add `role="progressbar"` on cultivation bar; localize `TextPanel.tsx:39` and `TooltipLayer.tsx:420`.
- **RC08-P3-02 [8A] Minor hotkey unwind, background nav guards & speed preset notes** (`H17:P3-1`, `H17:P3-3`, `N18:P3-5`, `C04:P3-2`): Unwind only top modal (`settingsOpen` vs `lensMenuOpen`) per `Esc` press; guard `Alt+ArrowLeft/Right`, `XBUTTON1/2`, and `P` against active modals/full-screens; document Observer `F` shortcut & speed presets vs v1.
- **RC08-P3-03 [8A] HUD geometric `climb_growth` fallback, Observer `Region view` zoom & hook dep hygiene** (`N17:P3-1`, `N17:P3-4`, `N17:P3-5`, `H17:P3-8`, `C04:P3-1`): Weight fallback `tu_vi_req` by `spec.climb_growth` in `hud_format.ts:177-186`; focus selected province or `resetView()` when `player_tile` is null (`App.tsx:484`); list `wireLocale` in `advanceSeason` deps and narrow `useShellHotkeys` effect deps via refs.
- **RC08-P3-04 [8A] `MapContextMenu` edge-flip/resize/`role="menuitem"`, `HudOverlaysMount` `eraLabel`/`sandboxMode`/`onRunUntil`, and `App.tsx` `outliner_pins_structured` pin sync** (`H17:P3-5`, `N18:P3-3`, `N18:P3-4`): Flip context menu across `(ctx.x, ctx.y)` near edges + resize listener + `role="menuitem"`; pass real era name + `sandboxMode`/`onRunUntil` in `HudOverlaysMount.tsx:419`; add `settingsOpen`/`fullScreenState.visible` defense-in-depth check on `ttd:map-context-menu`.
- **RC08-P3-05 [8A] Components, Widgets & Overlays polish + LOC headroom watch** (`N18:P3-1`, `H18:P3-1`, `H18:P3-2`, `H18:P3-4`, `H18:P3-5`, `H18:P3-6`, `H18:P3-7`, `H18:P3-8`, `H18:P3-9`, `H18:P3-10`, `H18:P3-11`): Keep `PlaceholderArt.tsx` (per standing user rule `placeholder-for-missing-art.md` — do NOT delete!) while renaming `FocusComparison`'s legacy `showPlaceholderArt` -> `showIcon` and cleaning dead `bootstrapError` + `en_PSEUDO` cacheKey in `window_runtime.ts`; use CSS font var & stable resize listener in `HistoricalChartCanvas`; align `LineageTreeCanvas` deceased fallback and `CharacterPortraitFrame` deceased desaturation (`!data.alive`); distinguish error pill border on parchment in `BuildPreflightStrip`; guard partial OPFS meta writes in `game_menu_storage.ts`; add pagination/truncation notice in `CompanionMaterialPicker`; narrow `TooltipLayer`'s `MutationObserver` off `document.body`; preserve `/assets/*` deployment mapping.
- **RC08-P3-06 [8B] `DaoDo` `runCommand` dep & `dao_filters.ts` stat-alias search** (`N19:P3-01`, `H19:P2-2`, `N19:P3-02`): Add `daoState?.glimpse_offers` to `runCommand` deps (`DaoDoScreen.tsx:341`); port v1 `SEARCH_STAT_ALIASES` (`dao_do_screen.gd:99-145`) into `dao_filters.ts:75`.
- **RC08-P3-07 [8B] `Inventory` destructive unbind copy, `Beasts` rename double-dispatch & `FormationBoard` unchecked `targetSlot`** (`N19:P3-04`, `N19:P3-05`, `H19:P3-4`): Rename `"Unbind / Discard"` -> `"Destroy Bound Artifact"` with armed confirm (`InventoryDetailPane.tsx:186`); deduplicate `BeastRenameRow` blur+click (`BeastsTab.tsx:67-84`) & reset `armedAction` on `colonies` update (`InsectsTab.tsx:79`); skip missing `targetSlot` edges (`FormationBoard.tsx:258`).
- **RC08-P3-08 [8B] 8B `titleKey` `.po` entries, `character_helpers` quality grades, lineage/portrait fallbacks, `Refining` fetch cache, `Tribulation` mount SFX & direct-boot Y200/seed** (`H19:P3-1`, `H19:P3-2`, `H19:P3-3`, `H19:P3-5`, `H19:P3-6`, `C04:P3-8`): Add 8 missing `titleKey` entries to `.po`; localize `qualityGrade()` for `en`/`zh_CN` (`character_helpers.ts:219`); surface real relative `age`/`realm_index`/`alive` & `sex` when available; don't cache failed `fetch` as `[]` permanently in `RefiningItemsTab`/`RefiningKilnAndNamedTab`; remove dead `useThunder` branch & guard mount `tribulation_wave` SFX in `tribulation/route.tsx:103,117`; guard direct-boot Y200 auto-import in `dao_data_client.ts:261`/`game_data_loader.ts:74` and increment practice duel seed dynamically.
- **RC08-P3-09 [8C] Missing ARIA `tablist`/`tab`/`aria-selected` on 9 windows (+ silent Sect tabs) & redundant `<WindowTooltipPortal />` mounts** (`N20:P3-1`, `N20:P3-2`): Add `role="tablist"`/`role="tab"`/`aria-selected` to `sect`, `provinces`, `economy`, `quests`, `relationships`, `news`, `codex`, `rankings`, and `world_legends` (restoring `tab_switch` cue on Sect tabs); remove redundant `<WindowTooltipPortal />` JSX from window routes (mounted once in `ShellWindowHosts.tsx:221`).
- **RC08-P3-10 [8C] 8C minor display, data & smoke polish** (`N20:P3-3`, `N20:P3-4`, `N20:P3-5`, `N20:P3-6`, `H20:P3-1`, `H20:P3-2`, `H20:P3-3`, `C04:P3-6`): Move `person_id` out of `FinderRow` inline text; compute real quest progress & target-place art; pass real `age`/`realm_index` to `resolvePortraitUrl` in `barter`, `relationships`, `rankings`, `world_legends`; add `<clipPath>` + ellipsis + `<title>` on Economy/World Legends SVG labels; populate `GREAT_SECTS_CATALOG` dynamically from world data instead of hardcoded `s1..s7`; rename stale `btn-succession-rebirth` testid; pass `auction_id: null` explicitly in `EconomySubTabs.tsx:264`; remove outdated mismatch banner at `auction/route.tsx:314` and fix stale `"5-tab"` comment at `economy/route.tsx:2`; sync `outliner_pins_structured` on pin in `App.tsx:261-271`; support `HEAD`/`Range` in `smoke_3browser_helpers.mjs:331`.

---

## Sub-Lane Split (8A/8B/8C)

All three sub-lanes have **strictly disjoint writable file sets** inside `v2/apps/web/` (shared shell helpers in `8A` land first or expose stable signatures before `8B`/`8C` consume them). Every modified file MUST remain `<= 600` LOC, contain `0` raw `#hex` outside `src/theme/`, and keep all font sizes `>= 10px`.

| Sub-Lane | Owned Directories / Files | Root Causes Owned | Key Verification Gates |
|---|---|---|---|
| **8A: Shell, Client, HUD, Theme, L10n, Components, Widgets, Overlays & Settings** | `v2/apps/web/src/{App.tsx,client/**,theme/**,l10n/**,ui/shell/**,ui/hud/**,ui/turn/**,ui/components/**,ui/widgets/**,ui/overlays/**,ui/settings/**,ui/tooltip/**}` + `v2/packages/bridge-types/` (build) | **P0 (8):** `P0-01..P0-08`<br>**P1 (22):** `P1-01..P1-22` (8A half of `P1-22`, `P1-47`)<br>**P2 (10):** `P2-01..P2-10` (8A slice of `P2-04`)<br>**P3 (5):** `P3-01..P3-05` | `tsc --noEmit` (0 errors); `node v2/apps/web/scripts/test-shell-units.mjs` (`40,960 / 40,960` EscRouter + WindowHost + FullScreenHost PASS); `RM4` matches `1`; `HudOverlaysMount.tsx` & `App.tsx` kept `< 570` LOC via extracted helpers; `rosewood.css` WCAG AA `>= 4.5:1`. |
| **8B: Cultivation, Combat & Craft Windows (9 Windows)** | `v2/apps/web/src/ui/windows/{character,inventory,dao_do,fight,tribulation,beasts,abode,refining,talismans}/**` | **P0 (7):** `P0-09..P0-15`<br>**P1 (10):** `P1-23..P1-32` (+ `CharacterPortraitFrame` half of `P1-22`, 8B `locked` in `P1-47`)<br>**P2 (4):** `P2-11..P2-14` (+ 8B slice of `P2-04`)<br>**P3 (3):** `P3-06..P3-08` | `tsc --noEmit` (0 errors); Dao Do Way Glimpse + Decline + 10 categories + TooltipLayer live test; `cull_colony` keep-count test; `VALID_UTILITY_CONTEXTS` 3-value test; `MULTI_JOB_KINDS` + `isAlchemyRecipe` exact category test; `FormationBoard` `"off"` lay mode; `Tribulation` auto-pill + `Phá Cảnh Phù` + confirm; `DaoDoScreen.tsx` & `tribulation/route.tsx` `<= 580` LOC. |
| **8C: World, Economy, Social & Reference Windows (15 Windows) + `smoke_3browser_*`** | `v2/apps/web/src/ui/windows/{market,sect,provinces,auction,barter,economy,quests,relationships,news,wiki,codex,rankings,world_legends,character_finder,succession}/**` + `v2/apps/web/scripts/smoke_3browser_*.mjs` | **P0 (5):** `P0-16..P0-20` (+ Succession completion hook from `P0-05`)<br>**P1 (15):** `P1-33..P1-47`<br>**P2 (2):** `P2-15..P2-16` (+ 8C slice of `P2-04`)<br>**P3 (2):** `P3-09..P3-10` | `tsc --noEmit` (0 errors); post-death Succession full E2E exit (heir / detach / retire / sandbox); Sect Elder/Head diplomacy + levers + treasury shop; Market trade at non-HQ town (`451/501`); Codex earned achievements `X / 50`; `smoke_3browser_wasm.mjs` passes with blockers + `overlay-perk_picker` + persistent `sim-cli`. |

**Recommended Execution Order:**
1. **Wave 11-Pre (Cross-Crate Wire + Build Green):** Land `sim-api` / `sim-session` DTO additions & backend fixes below, rebuild `@ttd/bridge-types/dist` (`RC08-P0-02`), and land the 4 compile-error fixes (`RC08-P0-01`, `P0-03`, `P0-09`, `P0-10`) first so `tsc --noEmit` is green across the workspace.
2. **Wave 11-Parallel:** Run **8A**, **8B**, and **8C** in parallel against the updated `@ttd/bridge-types` (8A exports `closeActiveFullScreen()` / `syncFullScreenBackVisible()` in `window_runtime.ts` and `REALM_FRAME_APERTURES` in `portrait_resolver.ts` with agreed signatures up front).
3. **Wave 11-Verify:** Run `test-shell-units.mjs`, `tsc --noEmit`, `smoke_3browser_wasm.mjs`, and visual screenshot verification on all touched screens.

---

## Cross-Crate Handoffs

### 1. `v2/crates/sim-api` + `v2/packages/bridge-types` (DTO & Wire Schema)
- Rebuild `v2/packages/bridge-types/dist` (`RC08-P0-02`) and widen `SimError` / `Reply` typing for domain error codes (`RC08-P1-01`).
- Add fields to generated DTOs:
  - `ItemCardDto`: `reserved: bool`, `consigned: bool`, `is_phu_bao: bool`, `is_natal: bool` (`RC08-P1-33`).
  - `CharacterView`: `sect_rank_id: Option<String>` (`RC08-P0-16`).
  - `SectView`: `treasury_shop: Vec<SectShopItemDto>` (`RC08-P0-17`).
  - `MarketView`: `is_local_market: bool`, `cargo_weight: f64`, `cargo_capacity: f64`, `claim_box_count: u32`, `has_shadow_desk: bool`, `shadow_fence_mult: f64`, `shadow_lots` (`RC08-P0-18`, `P1-34`).
  - `CodexStateView`: `achievements_total: u32` (`RC08-P0-19`).
  - `DaoDoView`: `has_pending_glimpse: bool` (`RC08-P0-11`).
  - `TalismanItemDto`: `active_contexts: Vec<String>`, `template_id: Option<String>`, `use_kind: String` (`RC08-P0-13`, `P1-23`, `P2-13`).
  - `RefiningItemDto`: `template_id: Option<String>` (`RC08-P2-13`).
  - `FormationBoardView`: `offense_talisman: Option<String>`, `defense_talisman: Option<String>` (`RC08-P1-23`).
  - `AbodeWorkDto`: `level: u32`, `max_level: u32` (`RC08-P1-30`).
  - `AuctionDetailView` / `AuctionLotDto`: `player_entered: bool`, `leader_name: Option<String>`, per-place `claim_boxes` (`RC08-P1-35`).
  - `BarterDetailView` / `Command::BarterCommit`: `peers: Vec<PeerSummaryDto>`, `partner_age`, `partner_realm_index`, `tier1_preview`, `player_boot`/`npc_boot` (`RC08-P1-36`).
  - `ProvinceDetailView` / `ProvincePlaceDto`: `is_famous: bool`, `resident_count: u32`, `region_name: String` (`RC08-P1-37`).
  - `QuestSummaryDto` / `QuestOfferDto`: `target_place_id`, `target_province_id`, `board_name` (`RC08-P1-38`).
  - `RelationshipsView` / `TieRowDto`: `person_name: String`, `debt_strength: f64` (separate from LT currency) (`RC08-P1-39`).
  - `SuccessionDetailView` / `HeirCandidateDto`: `karma_total: i32`, `karma_cost: i32`, `can_retire_peacefully: bool` (`RC08-P1-45`).
  - `WorldLegendsView` / `EconomyDetailView`: live `wars`, `relics`, `legends_total`/`fallen_legends_total`, sect treasuries, live goods, untruncated `spreads` (`RC08-P1-46`).
  - `ViewReq`: `Inventory` filter flags (`RC08-P1-33`), `CharacterFinder` `watched_only`/`sort_by`/`location_id` (`RC08-P1-38`, `P1-41`), `Rankings` `offset`/`query`/ladder mode (`RC08-P1-42`), `NewsFeed` category groups/`query` (`RC08-P1-43`), `PendingModalPayload::Mercy` opponent `age`/`realm_index` (`RC08-P2-08`).

### 2. `v2/crates/sim-session` (Views, Actions & Host Commands)
- `actions/dao.rs:497-504`: Match `views/dao.rs:608` (`glimpse_offers_with_manuals` + `&ctx.seed.to_string()`) (`RC08-P0-11`).
- `actions/refining_talisman.rs:413,711`: Clear both `sealing_job` & `extras["multi_job"]` and unreserve `target_item_id` (`RC08-P0-14`).
- `actions/sects_shop.rs:68-140`: Back treasury shop consumables/items cleanly (`RC08-P0-17`).
- `views/lifecycle.rs:171-189,332-433`: Fix `storyteller_presets` source (`storyteller_rules`), return `strike_waves: 0` for realms 0–1, populate `boss_id`/`replay_fight_id` post-attempt, and compute real `breakthrough_chance` (`RC08-P1-16`, `P1-26`).
- `actions/observer.rs:84-94,112-175`: Write `db.world.w_storyteller_rules` in `set_storyteller_rules`; unify replay lookup across `practice_fights`/`last_fight`/`w_world_ledgers["replays"]`; reuse `collect_character_art_pool_ids` in `player_owns_art` (`RC08-P1-16`, `P1-23`).
- `views/fight_compile*.rs`: Wire saved `offense_talisman`/`defense_talisman` into combat compilation (`RC08-P1-23`).
- `actions/refining.rs:78-79,121`: Forward `extra_key` custom inscription; implement dedicated `op_nurture_artifact` instead of aliasing `op_attune_natal` (`RC08-P1-28`, `P2-13`).
- `actions/abode_beasts.rs:154-160` & `views/craft_abode.rs:584-605`: Wake dormant colony on `set_colony_deploy(true)`; restrict `feed_item_ids` to `beast_core`/`core` (`RC08-P1-29`).
- `actions/economy_craft.rs:355` & `actions/abode_herbs.rs:148`: Honor `plot_index` + `field_plots` cap on `plant`; honor chosen `herb_id` in fallback replant (`RC08-P1-30`, `P2-14`).
- `views/world_market.rs:150-267,354-396`: Emit unit `stock`, `is_local_market`, `cargo_weight`/`cargo_capacity`, `has_shadow_desk`, and localize labels by `locale` (`RC08-P0-18`, `P1-34`, `P2-04`).
- `views/story.rs:287-312,580-615`: Negate `rival` `soft_strength`, split `debt_strength` from `debt_lt`, align variant elements in Wiki (`RC08-P1-39`, `P1-40`).
- `god_mode/ops_world.rs:407` & `ops_npc.rs:235`: Check `reset` before validating `mult` on `shift_land_qi`; reconcile `advance_realm` `amount` semantics (`RC08-P1-20`).
- `host_commands.rs:342,421`: Reject `TurnVerb::Explore` when explicit `target_id != player.location_id` (`RC08-P1-10`, `P1-37`).
- `lifecycle.rs:167` vs `actions/world_misc.rs:146`: Align `retire_peacefully` realm/level gate (`RC08-P1-45`).

### 3. `v2/apps/desktop` (Electron Main, Preload & Utility Process)
- Pass handshake `nonce` end-to-end across `preload/index.ts`, `main/index.ts`, and `sim-process.js` (`RC08-P0-07`).
- Emit `ttd:sim-crashed` on 2nd crash and forward via `preload/index.ts` `onSimCrashed` (`RC08-P1-04`).
- Add `load_from_slot` to `WORLD_REPLACE_COMMANDS`, `attempt_ascension` to `SEASON_ADVANCE_COMMANDS`, and dirty `worldDirtySinceAutosave` on all non-readonly/non-UI mutations in `sim-process.js` (`RC08-P1-03`).

### 4. `assets/data` & `assets/l10n`
- Hydrate `black_market_hub` onto `l42`, `l35`, `l1064` from `economy.json` in Y200/worldgen (`RC08-P1-34`).
- Backfill missing tooltip/settings/window-title `.po` keys in `assets/l10n/ui/{en,vi,zh_CN}.po` (`RC08-P1-13`, `P3-08`).

### 5. Out-of-Lane `R4_C04` Desktop / Edge / Tools Items (Routed to RC_09 / Tools / Desktop Lanes)
Explicitly preserved here so nothing from `R4_C04` is lost (not counted in RC_08's Web UI & Wire `RAW_INPUT`):
- `C04:P1-6`: `v2/tools/run_rust_mutation_gate.py` `RM3` anchor (`let wants_lethal = ...` in `arcs.rs:483`); note **`RM4` auto-heals once `RC08-P0-04` restores `esc_router.ts`**.
- `C04:P2-1`: `v2/apps/desktop/scripts/measure_desktop_rss.mjs` (WebGL2 probe context leak, shared vs private WorkingSet, `.ttd-sr-only` rail click, blocking modal timeout, graceful exit).
- `C04:P2-6`: 14 files `> 600` LOC in `desktop`, `edge`, `tools`, and `sim-api`.
- `C04:P2-10`: `v2/tools/run_rust_mutation_gate.py` compile-error detector (`could not compile` / `\nerror:`).
- `C04:P2-11`: `v2/apps/desktop/electron-builder.yml` missing `y200_prestate.json` + fuse manifest/integrity validation.
- `C04:P2-12`: `v2/edge/sim-cli/src/soak_cmd.rs` `p99_ms_per_season` null + parallel contention in `mean_ms_per_season`.
- `C04:P3-4`: `v2/apps/desktop/src/main/index.ts:32` `--smoke-exit` enabled in packaged builds.
- `C04:P3-5`: `v2/apps/desktop/src/main/sim-process.js` 512-byte peek assumption & Windows `fs.renameSync` retry/backoff.

---

## Rejected False Positives

### FP-01: `R4_C04 P1-10` — "`MeditateHeartDemon` returns stale pre-step `state_hash` in `ActionAck`"
- **Verdict:** **FALSE POSITIVE.**
- **Proof:** Direct inspection of `v2/crates/sim-session/src/host_commands.rs:165-189` and `v2/crates/sim-session/src/host.rs:347-368` shows:
  1. `MeditateHeartDemon` calls `let _ = self.step_with_observer(false, "", None);` (`host_commands.rs:172`).
  2. `step_with_observer` calls `self.recompute_sim_hash();` BEFORE returning (`host.rs:367`).
  3. `host_commands.rs:173-185` destructures `reply` and constructs a **fresh** `Reply::ActionAck { action, message, state_hash: U64Str::from_u64(self.sim_hash()), audio_cues }`.
  - The returned `state_hash` is already the freshly recomputed post-step hash; no fix needed.

### Rejected Sub-Claims & Fix Recommendations (Merged Findings Kept, Wrong Sub-Claims Struck)
1. **`R4_H17 P2-1` & `R4_C04 P3-3` fix recommendation ("keep `modal_open` before `in_fight` in `esc_router.ts` and document divergence"):** **REJECTED.** Keeping the swap breaks `10,240 / 40,960` rows in `test-shell-units.mjs` AND `RM4` in `run_rust_mutation_gate.py`, while `use_shell_hotkeys.ts:110` (`inFight = ... && !modalOpen`) already prevents Fight+Settings deadlocks when `esc_router.ts` restores exact v1 order (`RC08-P0-04`).
2. **`R4_C04 P3-7` sub-claim ("`views/craft_abode.rs:219-247` appends `crafting_formations` after `map_works` without deduping duplicate `work_id`s"):** **FALSE POSITIVE SUB-CLAIM.** Verified directly against `assets/data/map_works.json` (11 keys) and `assets/data/crafting_formations.json` (12 keys): key intersection is `∅` (`0` duplicates). (The other two sub-items in `C04:P3-7` — `tribulation` `use_talisman` and `economy` comment — are real and tracked in `RC08-P1-26` & `RC08-P3-10`.)
3. **`R4_N18 P3-1` fix recommendation ("delete `PlaceholderArt.tsx`"):** **REJECTED.** Standing user rule `placeholder-for-missing-art.md` (`MEMORY.md`) explicitly mandates showing `PlaceholderArt` for missing portraits/paintings rather than finished stand-ins (`RC08-P1-12` / `RC08-P3-05`). Keep `PlaceholderArt.tsx`; only rename `FocusComparison`'s legacy prop.

---

## Audit Traceability Appendix (305 / 305 Verified)

- **Raw Input Breakdown:** `N17` (5/12/9/5 = 31) + `H17` (1/6/10/8 = 25) + `N18` (1/14/13/6 = 34) + `H18` (0/9/11/11 = 31) + `N19` (6/20/14/5 = 45) + `H19` (1/11/15/6 = 33) + `N20` (5/21/10/6 = 42) + `H20` (3/14/14/6 = 37) + `C04` Web UI & Wire (5/9/7/6 = 27) = **305** (`P0=27, P1=116, P2=103, P3=59`).
- **Consolidated Accounting:** `20 P0 + 47 P1 + 16 P2 + 10 P3` (= **93** real root causes) `+ 1 FP` (`FP-01`) `+ 211 DUPLICATES_MERGED` = **305** exact (`0` dropped, `0` double-counted).
