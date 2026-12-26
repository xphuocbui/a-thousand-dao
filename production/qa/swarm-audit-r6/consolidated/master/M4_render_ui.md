MASTER_COUNTS: P0=6 P1=56 P2=59 P3=41 REG=80 PRE=82 DROPPED_DUPES=24

# Wave 13 Master Backlog — Section `M4` (Render, Audio & Web UI: Lanes `7A`, `7B`, `8A`, `8B`, `8C`)

- **Consolidated From:** `RC6_07_render_audio.md` (`68` RCs: `P0=2, P1=19, P2=23, P3=24`; `28 REG / 40 PRE`) + `RC6_08_web_ui.md` (`118` RCs: `P0=8, P1=47, P2=45, P3=18`; `67 REG / 51 PRE`) = `186` input RCs.
- **Conservation Proof:** `162` retained (`P0=6, P1=56, P2=59, P3=41`; `80 REG + 82 PRE = 162`) + `24` dropped/handed-out (`P0=4, P1=10, P2=9, P3=1`; `15 REG + 9 PRE = 24`) = **`186`** (`0` orphans, `0` Rust/Desktop/non-code duplicates inside `M4`, `0` internal `RC6_07`↔`RC6_08` double-counts).
- **Zero File Overlaps:** Strictly file-disjoint across all 5 `M4` lanes (`7A`, `7B`, `8A`, `8B`, `8C`) and across `M1` (`1A`/`1B`/`2A`/`2B`), `M2` (`3A`/`3B`/`4A`/`4B`), and `M3` (`5A`/`5B`/`5C`/`6`).
- **Contract Freeze Reference:** All cross-crate & internal seams locked on the shared Round 6 Cross-Consolidation board (`#70`–`#80`).

---

## 1. Per-Lane Breakdown & Strictly Disjoint File Ownership

| Wave 13 Lane | Exclusive Writable Paths (`v2/apps/web/...`) | P0 | P1 | P2 | P3 | Total | `REG` | `PRE` | Recommended Model Tier |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| **`7A`** | `src/render/webgl_host.ts`, `src/render/spike_scene.ts`, `src/render/map/**`, `src/ui/hud/{MapFloatingLabels.tsx,MapLensPopover.tsx,MapBottomBar.tsx}`, `src/ui/overlays/MapContextMenu.tsx` | 0 | 10 | 10 | 8 | **28** | 13 | 15 | `gemini-4-neon` (`high`) |
| **`7B`** | `src/render/resource_scope.ts`, `src/render/fight/**`, `src/render/dao_do/**`, `src/render/fx/**`, `src/audio/**` | 2 | 8 | 9 | 16 | **35** | 12 | 23 | `gemini-4-neon` (`high`) |
| **`8A`** | `index.html`, `src/{App.tsx,main.tsx,vite-env.d.ts,client/**,l10n/**,theme/**}`, `src/ui/{shell,hud,turn,input,outliner,components,widgets,overlays,settings,tooltip}/**` *(excl. `MapFloatingLabels.tsx`, `MapLensPopover.tsx`, `MapBottomBar.tsx`, `MapContextMenu.tsx` owned by `7A`)* | 2 | 17 | 20 | 10 | **49** | 26 | 23 | `gemini-4-neon` (`high`) |
| **`8B`** | `src/ui/windows/{abode,beasts,character,dao_do,fight,inventory,refining,talismans,tribulation}/**` | 1 | 13 | 11 | 2 | **27** | 14 | 13 | `gemini-4-neon` (`high`) |
| **`8C`** | `src/ui/windows/{auction,barter,character_finder,codex,economy,market,news,provinces,quests,rankings,relationships,sect,succession,wiki,world_legends}/**`, `scripts/smoke_3browser_*.mjs` | 1 | 8 | 9 | 5 | **23** | 15 | 8 | `gemini-helium` (`high`) / `neon` (`high`) |
| **Total `M4`** | **`7A ∩ 7B ∩ 8A ∩ 8B ∩ 8C = ∅`** | **6** | **56** | **59** | **41** | **162** | **80** | **82** | — |

---

## 2. Reconciled Deduplication & Handoff Ledger (`DROPPED_DUPES = 24`)

### 2A. Cross-Crate-Only `XCR-*` Handed Out of `M4` (`15` — Confirmed Owned by `M1`/`M2`/`M3`/External)

| Dropped ID | Sev | Tag | Confirmed Sole Owner | Summary & Board Lock |
|---|---|---|---|---|
| `XCR-P0-01` | P0 | `[REG]` | **`M3` (`5C`)** | `views/craft_abode.rs`: Auction `player_entered: false` & premature `"live"` lot 0 (`#76`). |
| `XCR-P0-02` | P0 | `[REG]` | **`M2` (`3B`/`4B`) + `M3` (`5A`/`5C`)** | `co_residing` multi-seam Rust desync (`extras["co_residing_with"]` + `separate_dao_lu`; `#74`, `#76`). |
| `XCR-P0-03` | P0 | `[REG]` | **`M3` (`5C`)** | `views/dao.rs`: `DaoSideTreeDto.free_remaining: 0` hardcoded (`#76`). |
| `XCR-P1-01` | P1 | `[REG]` | **`M3` (`5A`/`5C`)** | `actions/turn_cult_trib.rs`: Tribulation `replay_fight_id` not stored in `practice_fights` (`#76`). |
| `XCR-P1-02` | P1 | `[REG]` | **`M3` (`5C`)** | `views/craft_abode.rs`: Abode `price_mult: 1.0`, `max_level: 0`, invalid fallback work IDs (`#76`). |
| `XCR-P1-03` | P1 | `[REG]` | **`M3` (`5C`)** | `views/world_market.rs`: `MarketView.claim_box_count` ignores `claim:<place>:<player>` (`#76`). |
| `XCR-P1-04` | P1 | `[REG]` | **`M2` (`3B`)** | `sim-world/src/sects/members.rs`: `join_sect` rejects 13 Y200 branch halls (`RC6-03-P1-23`; `#74`). |
| `XCR-P1-05` | P1 | `[PRE]` | **`M1` (`1A`) + `M3` (`5C`)** | `SectView.diplomacy` omits vassals (`SectWarDto.{is_vassal,sect_key}`; `#76`, `#78`). |
| `XCR-P1-06` | P1 | `[REG]` | **`M2` (`3B`) + `M3` (`5A`/`5C`)** | Sect Treasury Shop empty (`SectEconomy::treasury_stock_for`, `RC6-03-P1-24`; `#74`, `#79`). |
| `XCR-P1-07` | P1 | `[REG]` | **`M1` (`1B`) + `M3` (`5B`/`6`)** | `SaveMeta.year: i32` + Desktop `save-slots.ts` manual slot year loss (`#76`, `#77`). |
| `XCR-P2-01` | P2 | `[PRE]` | **External `L10n-Batch`** | `assets/l10n/ui/zh_CN.po:10594` `history.great_project_completed` extra tokens (Batch API only; tracked in `WAVE13_MASTER_PLAN.md`, `#77`/`#78`). |
| `XCR-P2-02` | P2 | `[PRE]` | **External `Art`** | Missing `assets/icons/symbols/elem_{hu_khong,huyet}_cb.png` (tracked in `WAVE13_MASTER_PLAN.md`, `#77`/`#78`). |
| `XCR-P2-03` | P2 | `[PRE]` | **`M3` (`5A`/`5C`)** | Starter diagram synthesized in `views/fight.rs` rejected by `actions/observer.rs` (`no_diagram`; `#76`). |
| `XCR-P2-04` | P2 | `[REG]` | **`M3` (`5C`)** | `views/craft_abode_extra.rs`: stubbed `Vec::new()` for `sect_treasuries` & `BarterDetailView.peers` (`#76`). |
| `XCR-P3-01` | P3 | `[PRE]` | **`M1` (`1A`) + `M3` (`5C`)** | `build_character_finder`: `!p.is_beast` default filter + `CharacterFinderRowDto.is_beast: bool` (`#76`, `#78`). |

### 2B. Internal `RC6_07` ↔ `RC6_08` Deduplications (`9` = `5` Pure Handoffs + `4` Merged Hybrids)

| Dropped ID | Sev | Tag | Merged Into (`M4` Owner) | Disjoint Companion Action Preserved? |
|---|---|---|---|---|
| `RC607-P1-19` | P1 | `[PRE]` | `8A: RC608-P1-17` | Exact 1:1 duplicate (`App.tsx` `mapHostRef` effect ordering). |
| `RC607-P2-20` | P2 | `[PRE]` | `8A: RC608-P2-13` | Exact 1:1 duplicate (`PerkPickerOverlay.tsx:154` → `"sfx_daodo_keystone_awaken"`). |
| `RC607-P2-21` | P2 | `[REG]` | `8A: RC608-P2-18` | Exact 1:1 duplicate (`WorldSummaryView` climate fields + single `updateAudioWorldContext`). |
| `RC607-P2-22` | P2 | `[REG]` | `8A: RC608-P1-05` | Exact 1:1 duplicate (`use_shell_hotkeys.ts:148-152` `lensMenuOpen` early Escape). |
| `RC607-P2-23` | P2 | `[REG]` | `8B: RC608-P2-22` | Exact 1:1 duplicate (`FightScreen` + 4 FX routes OS `prefers-reduced-motion` preservation). |
| `RC608-P0-04` | P0 | `[PRE]` | `7B: RC607-P0-01` | **YES** — `8B` executes companion slice (`FightScreen.tsx:385-390,456`, `PlaybackBar.tsx:236`) under `IC-M4-04`. |
| `RC608-P1-01` | P1 | `[REG]` | `7B: RC607-P1-12` | **YES** — `8A` executes companion slice (`shell_nav_effects.ts:88`, `use_shell_media.ts`, `TopHudBar.tsx`) under `IC-M4-02`. |
| `RC608-P1-28` | P1 | `[REG]` | `7B: RC607-P1-18` | **YES** — `8B` executes companion slice (`FightScreen.tsx:118,136` single `preloadStems`) under `IC-M4-05`. |
| `RC608-P2-19` | P2 | `[PRE]` | `7A: RC607-P2-02`, `P2-07`, `P2-10` | **YES** — `8A` executes 3 companion slices (`App.tsx` `setLoopPaused` & `locale={activeLocale}`, `ShellWindowHosts.tsx:536` key) under `IC-M4-01`. |

### 2C. Inbound Handoffs Claimed Into `M4` From `M1` & `M3` (Zero Dupes, Zero Orphans)
- **From `M1` (`#73`/`#77`):** `HO601-07` → `8B: RC608-P1-22` + `8C: RC608-P1-37/P1-38/P2-33/P3-15`; `HO601-08` → `8A: RC608-P1-09`; `HO601-12` (`MapContextMenu.tsx:197-203` remove undeclared `label`, map `p*`→`"person"`) → folded into `7A: RC607-P1-06`; `HO601-13` → `8C: RC608-P1-37`; dead `dao_an` unseal UI cleanup → `8B: RC608-P1-27`; stale `sealing_job`/`cong_phap_manuals`/`at_war` cast deletion → `8B: RC608-P2-26`/`P1-26` & `8A: RC608-P2-18`.
- **From `M3` (`RC6_06` `#70`):** `XCR-P1-01` & `XCR-P1-02` → `8A: RC608-P1-02`/`P1-10`; `XCR-P1-03` → `8A: RC608-P1-15`; `XCR-P3-01` → `8A: RC608-P3-08`; `XCR-P3-02` → `8A: RC608-P3-04`; companion `"possess_npc"` in `port_protocol_helpers.ts` → `8A: RC608-P1-10`.

---

## 3. Locked Cross-Crate & Internal `M4` Interface Contracts

### 3A. Locked External Contracts (`M4` ↔ `M1`/`M2`/`M3`)

| ID | `M4` Lane | Partner(s) | Exact Locked Contract (`#70`–`#80`) |
|---|---|---|---|
| **IC-X01** | `7A` | `1A`, `5C` | **Map 10 Canonical Lens Slugs & Metadata (`v2/crates/sim-session/src/host_views.rs:309-358`):** Canonical slugs: `sect_realms` (`sects`/`political`), `geography` (`terrain`/`biomes`/`biome`), `qi_density` (`qi`), `population` (`development`), `tax_base` (`production`), `great_projects` (`works`/`projects`), `danger_beasts` (`danger`/`beasts`/`qi_danger`), `trade_routes` (`trade`/`goods`/`economy`), `diplomatic` (`diplomatic_war`/`wars`/`diplomacy`), `calamity` (`calamities`/`era`). Bidirectional alias decoding on BOTH sides. `5C` populates `metric_norm` for `great_projects`, `diplomatic`, `calamity` and populates optional `MapProvinceCell.region_holder_id: Option<String>`, `MapSnapshotView.{sect_labels: BTreeMap<String,String>, region_labels: BTreeMap<String,String>}` (`7A` checks `region_labels[String(id)] ?? region_labels["r"+id]`), `MapTravelerCluster.{lead_realm_tier: Option<u8>, route_tiles: Vec<[i32; 2]>}` (all `#[serde(default)]`). |
| **IC-X02** | `8A`, `8B` | `1A`, `5C` | **`PendingModalPayload` (`C-02`):** `WayGlimpse { offers: Vec<DaoWayOfferDto>, #[serde(default)] #[ts(optional = nullable)] way_id: Option<String> }` (`kind: "way_glimpse"`) and `TribulationReward { #[serde(default)] target_realm_index: i32, rewards: Vec<TribulationRewardDto> }` (`kind: "tribulation_reward"`). |
| **IC-X03** | `8A` | `1A`, `5C` | **Shell/Observer/Settings DTOs (`C-08`/`C-09`/`C-11`/`C-12`/`C-13`):** `WorldSummaryView` adds `playthrough_status: String`, `biome`/`region_name`/`climate_band: Option<String>`, `temp_c: Option<f64>` (NO `at_war` — use `player_at_war`). `ObserverDashboardView` adds `sandbox_enabled: bool`, `milestones: Vec<String>`, `arcs: Vec<ObserverWatchlistItemDto>`, `memorials: Vec<ObserverWatchlistItemDto>` (`ObserverWatchlistItemDto { id, name, subtitle, star_level: u8 }`), normalizing `"npc"`→`"person"` in `watched`. `PlaceDetailView` adds `residents: Vec<PlaceResidentSummaryDto>` (`{ person_id, name }`). `SettingsView` & `SettingsPatch` align 5 audio buses to `80/80/80/80/80` and add `retreat_wake_on_event: bool` (`true`), `retreat_wake_on_season_cap: bool` (`true`), `retreat_max_seasons: u32` (`20`, `1..=200`); all 19 `SettingsPatch` `Option`s `#[ts(optional = nullable)]`. |
| **IC-X04** | `8A` | `1B`, `5B`, `6` | **Electron Transport & Save-Slot IPC (`C-16`):** Both `8A` (`port_protocol_helpers.ts`) & `6` (`sim-protocol.js`) add `"possess_npc"` to `WORLD_REPLACE_COMMANDS`. `8A` (`electron_client.ts`) hoists `claimedHandshakePorts.has(nextPort)`, buffers unconsumed `handshakeReconnectMeta`, closes/failsAll on `onSimCrashed`. `8A` (`game_menu_storage.ts`) treats `window.ttdDesktop.*SaveSlot` strictly authoritative (zero OPFS/`localStorage` fallback) and returns `{ ok, error }` on delete. `6` keeps base64 `string` accepted alongside additive `Uint8Array \| Buffer` (`H14-P2-8`) so `8A` stays compile/runtime-safe during parallel Wave 13. |
| **IC-X05** | `8B`, `7B` | `1A`, `5A`, `5C` | **Cultivation/Craft/Combat Contracts (`C-04`/`C-07`):** (1) **`ItemCardDto`**: **NO `sealed: bool`** (`dao_an` retired in `turn_cult_treasures.rs:58-65`); ADD `#[serde(default)] #[ts(optional = nullable)] attuned_way_id: Option<String>`. (2) **`DaoDoView`**: ADD `is_player: bool`; **`DaoWayGraphView`**: ADD `element: Option<String>` (`7B` P3). (3) **`FormationBoardView`**: `5C` hydrates `offense_talisman`/`defense_talisman`; `5A` `set_fight_prep` both-null clears both on `preset_slot`. (4) **`AbodeDetailView`**: `price_mult` default `1.0`, ADD `is_rented: bool`, `can_leave_abode: bool`; `5A` adds `AbodeOp: "leave_abode"`. (5) **Refining Tier Lock**: `RefiningRecipeDto.tier` & `Command::RefiningOp.tier` are **1-based `1..=5`** (`8B` sends `1..=5`, renders `T${rec.tier}`); `ItemRecord.tier`, `RefiningItemDto.tier`, `TalismanPatternDto.tier`, `TalismanItemDto.tier` are **0-based `0..=4`** (`8B` renders `T${tier + 1}`). (6) **Refining/Talismans Ops**: `5A` threads `args.item_id` into `op_multi_begin`, delegates `op_multi_end` on active seal job to `cancel_sealing_job_inner`, supports `TalismanOp: "cancel_sealing_job"` & `"unslot_talisman"` + utility contexts `"evade"`/`"conceal"`. `TalismanItemDto` appends `slotted: bool`, `slot_index: Option<u32>`, `reserved: bool`, `consigned: bool`, `qty: u32` (default `1`); `TribulationDetailView` appends `pha_canh_count: u32`. (7) **`Beasts`**: `5A` keeps `VALID_COLONY_MODES = ["breed","maintain","dormant","harvest","guard","combat"]`; `8B` adds `"maintain"` and routes dormant `"Wake & Deploy"` to `set_colony_mode("combat")`. (8) **`CharacterView`**: `5C` populates `known_manuals` from `person.techniques` and directional `"master"`/`"disciple"` for `su_do`. |
| **IC-X06** | `8C` | `1A`, `3`, `4`, `5A`, `5C` | **World/Econ/Social Contracts (`C-03`/`C-06`/`C-10`/`C-11`/`C-12`):** (1) `AuctionDetailView.player_entered` & `5A` `matches_live_lot` (`lot_id ?? id ?? "lot_{idx+1}"`); `8C` sends `auction_id: null` on global Claim Box. (2) `MarketView` cargo/shadow/claim-box + `MarketPriceDto.{max_buy_qty: u32, base_value_lt: f64}`. (3) `Command::BarterCommit.{player_boot_lt,npc_boot_lt}` `#[ts(optional)]`; `8C` deletes `BARTER_BOOT_WIRE_SUPPORTED = false`. (4) `TieRowDto.debt_strength: f64` (`0..=100`); `debt_lt` currency only. (5) `co_residing` backed by `extras["co_residing_with"]` + `separate_dao_lu`. (6) `SectWarDto.{is_vassal: bool, sect_key: String}` + `SectView.player_expelled: bool`. (7) `SuccessionDetailView.playthrough_mode: String` + `can_retire_peacefully` level-cap/blocker gate. (8) `QuestSummaryDto.total_stages: Option<u32>`, `QuestBoardSlotDto.board_id` (`place_id`), `WorldLegendsView.{wars,relics}`, `CharacterFinderRowDto.is_beast: bool`. |

### 3B. Locked Internal `M4` Contracts (`7A`/`7B` ↔ `8A`/`8B`/`8C`)

| ID | Producer ↔ Consumer | Exact Locked Internal Contract |
|---|---|---|
| **IC-M4-01** | `7A` ↔ `8A` | **Map Shell Lifecycle & Popover:** `7A` (`map_host.ts`) exposes `setLoopPaused(paused: boolean)`; `8A` (`App.tsx`) moves `setReducedMotion`/`setColorblind`/`setSnapshot` sync AFTER `mountMapHost`, pauses map RAF on opaque non-WebGL full-screen routes & static `reduced_motion`, passes `locale={activeLocale}` to `<MapLensPopover>`, and keys `map_context` by `${entry.id}:${entry.subject}` (`ShellWindowHosts.tsx:536`). `7A` (`map_input.ts`) adds `[data-testid="full-screen-host"]` to `MODAL_BLOCKER_SELECTOR`. `8A` (`use_shell_hotkeys.ts:148-152`) removes early `lensMenuOpen` return and routes popover Escape through `EscRouter`. |
| **IC-M4-02** | `7B` ↔ `8A` | **`onTitleScreen` Audio Truth Table & Perk SFX:** `7B` (`audio_context.ts:96`) locks `const onTitleScreen = shell.onTitleScreen === true \|\| (world.onTitleScreen ?? true);` (safe on all `3x3` combinations including cold-boot `(false, undefined)`!). `8A` (`shell_nav_effects.ts:88`) sends `onTitleScreen: ids.includes("title_new_game")`; `use_shell_media.ts` is sole emitter of `world.onTitleScreen = !worldLoaded` + climate fields (delete duplicate `TopHudBar.tsx:166-177` & DOM `querySelector` checks). `8A` (`PerkPickerOverlay.tsx:154`) calls canonical `playGameSfx("sfx_daodo_keystone_awaken")` (already live in `ui_cues.ts:75`, zero `7B` alias change needed). |
| **IC-M4-03** | `8A` ↔ `7A`/`7B` | **Portal & Monotonic Z-Index Ladder (`theme/rosewood.css`):** `8A` portals `SettingsModal`, `TooltipLayer`, and `ToastStack` to `document.body` outside `bgContentRef.inert`, and defines monotonic CSS vars `--ttd-z-hud-stack: 42`, `--ttd-z-toast: 62`, `--ttd-z-places: 66`, `--ttd-z-observer-journal: 68`, `--ttd-z-god-mode: 70`, `--ttd-z-map-context: 71`, `--ttd-z-perk-picker: 75`, `--ttd-z-event-modal: 78`, `--ttd-z-picker: 82`, `--ttd-z-title-new-game: 84`, `--ttd-z-game-menu: 86`, `--ttd-z-settings-modal: 88`, `--ttd-z-tooltip-base: 90`. `7B` (`dao_events.ts:220`) removes capture-phase `stopImmediatePropagation()` on bare `D` so shell `D` toggle works cleanly. |
| **IC-M4-04** | `7B` ↔ `8B` | **Fight Wall-Clock `<= 3 flash/s` & `reduced_motion`:** `7B` adds `playbackSpeed?: number` (default `1`, clamped `>= 1`) to `EvalFrameOptions` / `clampFlashEvents` (`FLASH_WINDOW_MS * Math.max(1, playbackSpeed)`) AND live wall-clock `FlashSafetyLimiter` (`performance.now()`, `<= 3` in `1000 ms`) on `FightScene.setPlaybackSpeed(effectiveSpeed)`. `8B` (`FightScreen.tsx:385-390,456`) computes `effectiveSpeed = playing ? speed * paceMult : 1` and passes it to both `FightScene.setPlaybackSpeed` and `evalFightFrame`. `7B` drops additive/KO/T3/tribulation flipbooks under `reducedMotion`, freezes non-additive heal at `progress = 0.48, opacity <= 0.35`, multiplies `shatterFlash` by `motionOn`, and counts ward shatters in `candidateFlashMs`. `8B` ORs OS `prefers-reduced-motion: reduce` with `settings.reduced_motion` across `FightScreen` + 4 FX routes and persists `Calm`. |
| **IC-M4-05** | `7B` ↔ `8B` | **Single-Budget Combat SFX Preload:** `8B` (`FightScreen.tsx:118`) computes `preloadStems = collectFightPreloadStems(...)` once, passes `{ isTribulation, preloadStems }` into `createLiveCombatSfxMixer`, and deletes duplicate `loader.preloadMany` at `:136`. `7B` trims omitted-`preloadStems` fallback in `audio_runtime.ts:285-296` to `CINEMA_OPENING_STEMS` (`<= 1.2 MiB`) and exempts pinned `ui/*` cues from LRU eviction in `sfx_loader.ts`. |

---

## 4. Mandatory Pre-Edit Tight-LOC Split Watchlist (`<= 600` TS/TSX/MJS Hard Cap)

Every file below with **`<= 55` LOC headroom** that receives Wave 13 edits **MUST** execute its pre-edit split BEFORE applying functional patches.

| Priority | Lane | File (`v2/apps/web/...`) | Live LOC | Headroom | Mandatory Pre-Edit Split Seam |
|---|---|---|---:|---:|---|
| **CRITICAL** | `7A` | `src/render/map/map_scene.ts` | **599** | **1** | Extract pointer/context repick & label projection bridge → `map_scene_interact.ts` (~120 LOC). |
| **CRITICAL** | `8C` | `scripts/smoke_3browser_wasm.mjs` | **598** | **2** | Extract Playwright page-event/assertion runner → `scripts/smoke_3browser_runner.mjs` (~180 LOC). |
| **CRITICAL** | `7B` | `src/audio/music_director.ts` | **597** | **3** | Extract stinger/follow-up state machine → `music_stinger_state.ts` (~110 LOC). |
| **CRITICAL** | `8B` | `src/ui/windows/fight/FightScreen.tsx` | **594** | **6** | Extract playback loop / audio-sync / hotkey hooks → `fight/use_fight_playback.ts` (~180 LOC). |
| **CRITICAL** | `7B` | `src/audio/audio_engine.ts` | **592** | **8** | Extract master bus/compressor chain & media-element tracking → `audio_bus_graph.ts` (~130 LOC). |
| **CRITICAL** | `8B` | `src/ui/windows/dao_do/DaoDoScreen.tsx` | **588** | **12** | Extract session bootstrap / subject-reset / keyboard effects → `dao_do/use_dao_session.ts` (~160 LOC). |
| **HIGH** | `7B` | `src/render/dao_do/medallion_atlas.ts` | **578** | **22** | Extract URL resolver helpers → `medallion_urls.ts` if >590 LOC. |
| **HIGH** | `7B` | `src/render/fx/non_combat_fx.ts` | **576** | **24** | Delegate flipbook cache epoch/cleanup cleanly to `non_combat_fx_canvas.ts` (300 LOC). |
| **HIGH** | `8A` | `src/l10n/l10n.ts` | **574** | **26** | Extract `ensureReverseEnLookup` + ambiguity filter → `l10n/reverse_lookup.ts` (~90 LOC). |
| **HIGH** | `8A` | `src/ui/components/window_runtime.ts` | **573** | **27** | Extract LRU `viewCache` / `tooltipCache` store → `components/window_cache.ts` (~120 LOC). |
| **HIGH** | `7B` | `src/audio/sfx_mixer.ts` | **572** | **28** | Extract tribulation strike/boss dispatch → `sfx_tribulation.ts` (~90 LOC). |
| **HIGH** | `8A` | `src/ui/hud/use_world_session.ts` | **570** | **30** | Extract unified mutation queue & reconnect coordinator → `hud/session_mutation_queue.ts` (~140 LOC). |
| **HIGH** | `8B` | `src/ui/windows/fight/FormationBoard.tsx` | **569** | **31** | Extract prep-talisman panel + localized labels → `fight/FormationPrepPanel.tsx` (~130 LOC). |
| **HIGH** | `8A` | `src/ui/tooltip/TooltipLayer.tsx` | **567** | **33** | Extract positioning / pending-timeout / `aria-describedby` helpers → `tooltip/tooltip_layout.ts` (~130 LOC). |
| **HIGH** | `8B` | `src/ui/windows/character/CharacterTabs.tsx` | **566** | **34** | Extract `buildLineageGraph` → `character/character_lineage.ts` (~140 LOC). |
| **HIGH** | `7B` | `src/render/fight/vfx_timeline.ts` | **555** | **45** | Extract flipbook `reducedMotion` gating & frame clamping → `vfx_flipbook_eval.ts` (~80 LOC). |
| **HIGH** | `8B` | `src/ui/windows/fight/fight_dashboard_data.ts` | **555** | **45** | Extract localized fight verdict/log strings → `fight/fight_l10n.ts` (~140 LOC). |
| **HIGH** | `7A` | `src/ui/overlays/MapContextMenu.tsx` | **548** | **52** | Extract action-eligibility predicates & `.po` label helpers → `map_context_actions.ts` (~140 LOC). |
| **MEDIUM** | `8A`/`7B`/`8C` | `dao_scene.ts` (560, `7B`), `CharacterOverviewTab.tsx` (556, `8B`), `shared_session.ts` (553, `8A`), `GameMenuOverlay.tsx` (552, `8A`), `App.tsx` (549, `8A`), `combat_cues.ts` (547, `7B`), `ShellWindowHosts.tsx` (546, `8A`), `GodModeDrawer.tsx` (542, `8A`), `HistoricalChartCanvas.tsx` (541, `8A`), `barter/route.tsx` (540, `8C`), `port_protocol.ts` (538, `8A`), `market/route.tsx` (533, `8C`), `halo_mesh.ts` (531, `7B`), `fight_scene.ts` (530, `7B` → extract `flash_safety.ts`), `character_finder/route.tsx` (530, `8C`), `sect/route.tsx` (526, `8C`), `tribulation/route.tsx` (526, `8B`), `LineageTreeCanvas.tsx` (526, `8A`), `HudOverlaysMount.tsx` (525, `8A`), `provinces/route.tsx` (516, `8C`), `market_helpers.ts` (511, `8C`), `succession/route.tsx` (509, `8C`), `PlacesPanelOverlay.tsx` (507, `8A`), `po_parser.ts` (502, `8A`), `EventDialogueModal.tsx` (500, `8A`) | 500–560 | 40–100 | Keep every file strictly `<= 580` LOC after Wave 13 edits; extract helper module rather than crossing `600`. |

---

## 5. Lane `7A` Final Backlog (`28` Items: `0 P0, 10 P1, 10 P2, 8 P3`; `13 REG / 15 PRE`)

**Exclusive Files:** `v2/apps/web/src/render/{webgl_host.ts,spike_scene.ts,map/**}`, `v2/apps/web/src/ui/hud/{MapFloatingLabels.tsx,MapLensPopover.tsx,MapBottomBar.tsx}`, `v2/apps/web/src/ui/overlays/MapContextMenu.tsx`.
**Mandatory Pre-Edit Splits:** Split `map_scene.ts` (`599` LOC → `map_scene_interact.ts`) and `MapContextMenu.tsx` (`548` LOC → `map_context_actions.ts`) BEFORE editing.

### `7A` P1 Backlog (`10` — All With Mandatory Regression Tests)

- **`RC607-P1-01` `[REG]`** — `paper_hi` full-res hysteresis (`6 -> 8`) exceeds `PAPER_HI_BUDGET_BYTES` (`96 MiB`) and destroys ready `0.5x` stand-ins (`map_paper_chunks.ts:10,21-22,96-105`, `map_progressive_cache.ts:250-276`).
  - *Fix:* Lower `FULL_RES_EXIT_CHUNKS = 6` / `FULL_RES_ENTER_CHUNKS = 5` (strictly `<= 96 MiB`) or compute dynamic scale from `budgetBytes / visibleCount`; verify budget feasibility BEFORE evicting ready `0.5x` stand-ins and perform atomic swap on `1.0x` upload.
  - *Regression Test (`src/render/map/__tests__/map_progressive_cache_budget.test.ts`):* Drive `MapProgressiveCache` with 7 and 8 visible chunks under `96 MiB`; assert `usedBytes <= PAPER_HI_BUDGET_BYTES`, zero visible chunks revert to `"empty"` while `0.5x` exists, and `6->7->8->5` produces zero thrash.
- **`RC607-P1-02` `[REG]`** — Aborted `paper_hi` chunk fetch race poisons `retryAtMs` (+5 s) and kills fresh load (`map_progressive_cache.ts:213-220,304-345`).
  - *Fix:* Add monotonically incrementing `slot.loadGen` bumped on abort/evict/start; check `slot.loadGen !== myGen || ctrl.signal.aborted` in `.then()`/`.catch()` and never penalize `retryAtMs` on abort.
  - *Regression Test (`src/render/map/__tests__/map_progressive_cache_abort_race.test.ts`):* Start fetch #1 for `"c_0_0_full"`, abort/evict, re-request `"c_0_0_full"` (fetch #2), reject fetch #1, resolve fetch #2 → assert `retryAtMs === 0` and final state `"ready"` with fetch #2 texture.
- **`RC607-P1-03` `[REG]`** — GLSL ES 3.00 / WebGL2 UB: 20 reversed `smoothstep(hi, lo)` calls (`map_alive_accents.ts` 8, `map_essence_weave_shader.ts` 4, `map_shaders.ts` 5, `spike_scene.ts` 3) + non-uniform `fwidth(r)` after `discard` (`map_alive_accents.ts:115-116`).
  - *Fix:* Replace all 20 with `1.0 - smoothstep(lo, hi, x)` and hoist `float fw = max(fwidth(r), 0.008);` above `if (r > 1.0) discard;`.
  - *Regression Test (`src/render/map/__tests__/glsl_es300_ub_7a.test.ts`):* Static invariant scan over all `7A` GLSL strings asserting 0 reversed numeric `smoothstep(hi, lo)` calls and 0 `fwidth`/`dFdx`/`dFdy` after conditional `discard;`.
- **`RC607-P1-04` `[REG]`** — `map_input.ts:134-138` `pointerup(button=2)` wipes right-drag state before Windows/Linux `contextmenu` fires.
  - *Fix:* Retain `suppressNextContextMenu = this.rightDragged` (with 250 ms timestamp window) consumed once by `contextmenu` on `pointerup(button=2)` before clearing `rightPressPos`.
  - *Regression Test (`src/render/map/__tests__/map_input_right_drag.test.ts`):* Simulate `pointerdown(2,100,100)`→`pointermove(140,100)`→`pointerup`→`contextmenu` → assert `onContextPick` NOT called and `preventDefault()` IS called; short 3 px click → `onContextPick` called once.
- **`RC607-P1-05` `[REG]`** — `MapContextMenu` outside-RMB repick lacks 10 px right-drag guard and HUD/drawer hit-block check (`MapContextMenu.tsx:308-320`, `map_scene.ts:503-508`). *(Pre-edit split: `map_scene_interact.ts`, `map_context_actions.ts`.)*
  - *Fix:* Track RMB drag distance (`<= 10 px`) in `MapContextMenu`, close-without-repick when clicking non-canvas / HUD / drawer elements, and guard `pickContextAtClient` with `document.elementFromPoint(x, y) === this.canvasRef`.
  - *Regression Test (`src/ui/overlays/__tests__/MapContextMenu.repick.test.tsx`):* Right-click HUD closes without `onRepick`; 25 px RMB drag on canvas closes without `onRepick`; short RMB click on canvas invokes `onRepick` once.
- **`RC607-P1-06` `[REG]`** — `MapContextMenu` async `resolvedSeatId` hijacks wilderness/province right-clicks (corrupting Outliner pin & Travel/Blink) + `HO601-12` undeclared `label` & missing `p*`→`"person"` on `outliner_pins_structured` (`MapContextMenu.tsx:86-115,171-203,370-405`). *(Pre-edit split: `map_context_actions.ts`.)*
  - *Fix:* Separate `clickedPlaceId` (`ctx.placeId`) from `provinceSeatId` (`resolvedSeatId`); anchor `pinId`, Travel, and Blink strictly to the clicked subject; at `:197-203` (`HO601-12`) remove undeclared `label` field from `outliner_pins_structured` entry and map `targetPin.startsWith("p") ? "person" : ...`.
  - *Regression Test (`src/ui/overlays/__tests__/MapContextMenu.subject_integrity.test.tsx`):* Open on wilderness/province (`placeId: null, provinceId: 42, tile: [120, 88]`) while async mock resolves `seat_id: "seat_north"` → assert `pinId === "v42"` before/after resolution, Travel dispatches `[120, 88]`, structured pin omits `label`, and `p*` pins emit `kind: "person"`.
- **`RC607-P1-07` `[REG]`** — `MapContextMenu.tsx:72,370-405,511-524` leaves mortal actions (`Travel Here`, `Blink`, `Claim / Open Abode`) enabled in detached Observer Mode.
  - *Fix:* Gate mortal actions on `!observerModeActive` (disable/hide with observer tooltip), retaining `Inspect`, `Pin`, and `Watch Traveler`.
  - *Regression Test (`src/ui/overlays/__tests__/MapContextMenu.observer.test.tsx`):* Render with `observerModeActive: true` → mortal buttons absent/disabled, read-only actions enabled; `false` → mortal actions restored.
- **`RC607-P1-08` `[PRE]`** — Strategic lens parity & Rust/TS contract mismatch (`IC-X01`: `map_palettes.ts`, `map_scene.ts`, `MapBottomBar.tsx`, `MapLensPopover.tsx`, `map_input.ts`). *(Pre-edit split: `map_scene_interact.ts`.)*
  - *Fix:* Implement all 10 canonical slugs + aliases from `IC-X01` (add `calamity`, remove `sect_realms` collapse), shade `diplomatic` from `metric_norm` (war/feud/ally/neutral, not 34% blue-wash), render dynamic active-lens swatch legend in `MapBottomBar` Row 1 (removing Row 2 duplication), and bind `Shift+1..0` hotkeys (gated by `MODAL_BLOCKER_SELECTOR`).
  - *Regression Test (`src/render/map/__tests__/map_lenses_parity.test.ts`):* Assert all 10 slugs + aliases (`sects`, `biomes`, `terrain`, `development`, `danger`, `trade`, `wars`, `calamities`) map distinctly; `diplomatic` yields distinct RGB for war/feud/ally/neutral on identical `color_slot`; `MapBottomBar` Row 1 renders active swatches and `Shift+1..0` triggers `onLensChange`.
- **`RC607-P1-09` `[PRE]`** — Bottom safe margin (`72–78 px`) under-clears the ~`100–106 px` 3-row `MapBottomBar` (`map_camera.ts:66`, `map_labels.ts:285`, `map_label_layout.ts:198`).
  - *Fix:* Unify `MAP_BOTTOM_SAFE_MARGIN_PX = 112` (or `ResizeObserver` bar height `+ 8 px`) across `map_camera.ts`, `map_labels.ts`, and `map_label_layout.ts`.
  - *Regression Test (`src/render/map/__tests__/map_safe_margins.test.ts`):* At `1280x720` and `1920x1080` with `bottomSafePx = 112`, assert fit-zoom southern continent edge and all projected labels satisfy `screenY + halfHeight <= viewportH - 112`.
- **`RC607-P1-10` `[PRE]`** — Hardcoded Vietnamese-only Great Sect & Region floating labels + thinner sect halo stroke vs oracle (`map_labels.ts:33-42,57-63`, `MapFloatingLabels.tsx:86`; `IC-X01`).
  - *Fix:* Accept `locale` + snapshot `sect_labels` / `region_labels` (`region_labels[String(id)] ?? region_labels["r"+id]`) with locale fallback (`name_han` for `zh_CN`, `name` for `vi`/`en` per `han-viet-terminology.md`) and dynamic 2-line wrapping; update `MapFloatingLabels.tsx:86` stroke to `clamp(round(fs * 0.34), 5, 8)` (terrain) / `clamp(round(fs * 0.34) + 1, 6, 9)` (analytical).
  - *Regression Test (`src/render/map/__tests__/map_labels_l10n_halo.test.tsx`):* Assert `zh_CN` renders Hanzi with 0 Vietnamese fallbacks; snapshot override supersedes default; `fontSize = 24` renders `8.0px` (terrain) / `9.0px` (analytical) stroke.

### `7A` P2 & P3 Backlog (`10 P2`, `8 P3`)

- **`RC607-P2-01` `[REG]`**: Add `[data-testid="full-screen-host"]` to `MODAL_BLOCKER_SELECTOR` (`map_input.ts:21`) and call `input.clearPressedKeys()` on modal open / blur (`map_scene.ts:299-313`).
- **`RC607-P2-02` `[PRE]`** *(+ `8A` companion `IC-M4-01`: `App.tsx:416` passes `locale={activeLocale}`)*: Add outside-click dismiss, focus trap + initial focus + focus return, and optional `locale` prop to `MapLensPopover.tsx`; wire `aria-expanded`/`aria-haspopup`/`aria-controls` on `MapBottomBar.tsx:305-315`.
- **`RC607-P2-03` `[REG]`**: Compare `region_holder_id` / `owner_sect_id` (`IC-X01`) instead of modulo-4 `color_slot` in `map_border_lines.ts:27-36` & `map_scene_helpers.ts:145-157`.
- **`RC607-P2-04` `[PRE]`**: In `map_context_actions.ts` / `MapContextMenu.tsx`: add `Teleport` (`op_teleport`), `Tile Details` on unheld/wild tiles, disable `Travel Here` on `is_self_tile`, gate `Blink` on `can_blink`, and enable `Open Abode` only on `is_player_abode`.
- **`RC607-P2-05` `[PRE]`**: Render traveler medallion disc + cluster count badge (`>1`) in `map_markers.ts:210-235` and realm jewel + Bezier travel arcs from `lead_realm_tier`/`route_tiles` (`IC-X01`).
- **`RC607-P2-06` `[REG]`**: Decouple module-level `loadManifest()` (`map_progressive_cache.ts:56-69,195-206`) from mount 1's `AbortSignal`.
- **`RC607-P2-07` `[REG]`** *(+ `8A` companion `IC-M4-01`: `ShellWindowHosts.tsx:536` key)*: Reset `status`, `busy`, `resolvedSeatId` on `[ctx.subject, ctx.provinceId, ctx.placeId, ctx.x, ctx.y]` in `MapContextMenu.tsx`.
- **`RC607-P2-08` `[PRE]`**: Route `MapContextMenu.tsx` labels through `.po` `t(...)` keys and clear `setStatus(null)` on `map-ctx-traveler-watch` (`:457-462`).
- **`RC607-P2-09` `[PRE]`**: Add dedicated `ui.map.bottom_bar.label` and compact `ui.map.lens.traveler.elites_short` keys in `en.po`/`vi.po` (inline `zh` fallback, never edit `zh_CN.po`) for `MapBottomBar.tsx:76,236`.
- **`RC607-P2-10` `[PRE]`** *(+ `8A` companion `IC-M4-01`: `App.tsx:143-265` calls `setLoopPaused`)*: Add `setLoopPaused(paused: boolean)` on `MapHost` (`map_host.ts:97,145`) and switch to dirty-driven `requestRender()` when static under `reduced_motion`.
- **`RC607-P3-01` `[REG]`**: Guard `w > 0 && h > 0` and unify `setViewport()` sync (`map_scene.ts:320-333,505-506`).
- **`RC607-P3-02` `[REG]`**: Read chimney smoke params & `place_symbols.px` from `assets/data/ui_hud.json` and exclude `"market"` (`map_alive_accents.ts:20-64,255,305`).
- **`RC607-P3-03` `[PRE]`**: Align `map_alive_accents.ts:4-5,147,264` docstring with implemented `WorldRingKind = "great_project"`.
- **`RC607-P3-04` `[PRE]`**: Multiply overflow vector by `uGridSize` before `length(...)` in `map_terrain_shader.ts:227-228`.
- **`RC607-P3-05` `[PRE]`**: Sync viewport before `this.alive?.update(...)` in `map_scene.ts:294-312`.
- **`RC607-P3-06` `[PRE]`**: Replace approximate `pow(..., 2.2)` with exact piecewise `srgbToLin` in `map_shaders.ts:104`.
- **`RC607-P3-07` `[PRE]`**: Normalize empty `url === ""` to `null` in `map_markers.ts:313-318`.
- **`RC607-P3-08` `[PRE]`**: Apply oracle `(12, 8)` cursor offset before clamping in `MapContextMenu.tsx:138-140`.

---

## 6. Lane `7B` Final Backlog (`35` Items: `2 P0, 8 P1, 9 P2, 16 P3`; `12 REG / 23 PRE`)

**Exclusive Files:** `v2/apps/web/src/render/{resource_scope.ts,fight/**,dao_do/**,fx/**}`, `v2/apps/web/src/audio/**`.
**Mandatory Pre-Edit Splits:** Split `music_director.ts` (`597` → `music_stinger_state.ts`), `audio_engine.ts` (`592` → `audio_bus_graph.ts`), `sfx_mixer.ts` (`572` → `sfx_tribulation.ts`), `vfx_timeline.ts` (`555` → `vfx_flipbook_eval.ts`), and extract `fight/flash_safety.ts` from `fight_scene.ts` (`530`) BEFORE editing.

### `7B` P0 Backlog (`2` — Both With Mandatory Regression Tests)

- **`RC607-P0-01` `[PRE]`** *(Primary `7B` + Coordinated Companion Slice in `8B`: merged `RC608-P0-04` under `IC-M4-04`)* — Fight `<= 3 flash/s` photosensitivity cap runs in sim `tMs` instead of wall-clock time (`palette.ts:125-174`, `vfx_timeline.ts:297`, `fight_scene.ts`).
  - *Fix (`7B`):* Add `playbackSpeed?: number` (default `1`, `>= 1`) to `EvalFrameOptions` / `clampFlashEvents` (`FLASH_WINDOW_MS * Math.max(1, playbackSpeed)`), and add stateful wall-clock `FlashSafetyLimiter` (`performance.now()`, rolling `1000 ms`, cap `3`) in `fight/flash_safety.ts` wired to `FightScene.setPlaybackSpeed(effectiveSpeed)`. *(Companion `8B` passes `effectiveSpeed = playing ? speed * paceMult : 1` in `FightScreen.tsx` + `PlaybackBar.tsx`.)*
  - *Regression Test (`src/render/fight/__tests__/flash_safety_wallclock.test.ts`):* (1) Feed 12 flashes 350 sim-ms apart at `playbackSpeed: 4` & `5.8` → assert every rolling `1000 ms` real-time window admits `<= 3` (`speed: 1` preserves first 3). (2) Drive `FlashSafetyLimiter` with `nowMs = [0,100,200,300,400,999,1001]` → assert `0,100,200,1001` pass and `300,400,999` reject.
- **`RC607-P0-02` `[PRE]`** — Fight `reduced_motion` (`Calm`) fails to suppress 16-frame additive strobe flipbooks and `vfx_ward_mandala` `shatterFlash` (`vfx_timeline.ts:464-471,546`, `fight_scene_layers.ts:130-169`, `shaders/backdrop_and_ui.ts:349-355,427-429`, `vfx_timeline_scan.ts:163-169`). *(Pre-edit split: `vfx_flipbook_eval.ts`.)*
  - *Fix:* Under `opts.reducedMotion === true`, drop all additive/impact/KO/T3/tribulation flipbooks (`imp_*`, `t3_*`, `trib_tk_*`, `additive === true`), freeze non-additive heal at `progress = 0.48, opacity <= 0.35`, hide additive flipbook meshes defensively in `fight_scene_layers.ts`, multiply `shatterFlash *= motionOn;` in `backdrop_and_ui.ts`, and push ward-shatter timestamps into `candidateFlashMs`.
  - *Regression Test (`src/render/fight/__tests__/reduced_motion_safety.test.ts`):* (1) `evalFightFrame(..., { reducedMotion: true })` yields 0 additive/KO/T3/tribulation flipbooks and clamps heal to `progress === 0.48, opacity <= 0.35`. (2) Shader source asserts `shatterFlash` multiplied by `motionOn`; 5 rapid ward shatters within `900 ms` yield `<= 3` admitted flashes.

### `7B` P1 Backlog (`8` — All With Mandatory Regression Tests)

- **`RC607-P1-11` `[REG]`** — `AudioRuntime.playSfx("tribulation_pass")` immediately overwrites `"dawn_of_a_new_realm"` stinger (`audio_runtime.ts:274-279`, `music_director.ts:218-226,283-284`). *(Pre-edit split: `music_stinger_state.ts`.)*
  - *Fix:* In `music_director.ts`, assign `preferredTrackId: stingerTrackId` AFTER `...this.lastCtx`; in `audio_runtime.ts`, trigger stinger directly without pre-evaluating `"after_the_tribulation_rain"`, and preserve pending follow-up across Tribulation → Map exit until consumed.
  - *Regression Test (`src/audio/__tests__/tribulation_pass_stinger.test.ts`):* Assert `"dawn_of_a_new_realm"` starts immediately on `playSfx("tribulation_pass")`, survives closing Tribulation screen, and transitions to `"after_the_tribulation_rain"` on `ended`.
- **`RC607-P1-12` `[REG]`** *(Primary `7B` + Coordinated Companion Slice in `8A`: merged `RC608-P1-01` under `IC-M4-02`)* — `deriveAudioContexts` `onTitleScreen` shadowed by explicit `shell.onTitleScreen = false` (`audio_context.ts:96`).
  - *Fix (`7B`):* Lock `const onTitleScreen = shell.onTitleScreen === true || (world.onTitleScreen ?? true);` (safe on all `3x3` combinations including cold-boot `(false, undefined)` and Load-Save-from-Title `(false, true)`). *(Companion `8A` removes duplicate `TopHudBar.tsx` emitter & DOM queries.)*
  - *Regression Test (`src/audio/__tests__/audio_context_title_truth_table.test.ts`):* Exhaustively assert all 9 `(shell.onTitleScreen, world.onTitleScreen) ∈ {undefined, false, true}²` cases: in-world music/ambience activates ONLY on `(false, false)` and `(undefined, false)`.
- **`RC607-P1-13` `[REG]`** — Newly introduced GLSL ES 3.00 §8.3 UB `smoothstep(32.5 * spread, 19.0 * spread, rWorld)` in `dao_do/sky_shader.ts:156`.
  - *Fix:* Replace with `1.0 - smoothstep(19.0 * spread, 32.5 * spread, rWorld)`.
  - *Regression Test (`src/render/dao_do/__tests__/glsl_es300_ub_7b.test.ts`):* Assert 0 reversed `smoothstep(hi, lo)` expressions in `SKY_FRAG`.
- **`RC607-P1-14` `[PRE]`** — GLSL ES 3.00 §8.3 UB: 7 reversed `smoothstep(hi, lo)` sites (`fight/shaders/fields.ts:112,114,131,140(x2)`, `dao_do/vortex_mesh.ts:80`, `dao_do/halo_mesh.ts:182`).
  - *Fix:* Replace all 7 with `1.0 - smoothstep(lo, hi, x)`.
  - *Regression Test (`src/render/dao_do/__tests__/glsl_es300_ub_7b.test.ts`):* Scan all `7B` shader exports under `render/{fight,dao_do,fx}/**/*.ts` and assert 0 reversed `smoothstep`.
- **`RC607-P1-15` `[PRE]`** — GLSL ES 3.00 §8.2 UB: 12 `pow(negative, 2.0)` ANGLE D3D11 NaN-poisoning sites (`fight/shaders/fields.ts:48,49,64(x2),80,113,114,139`, `fight/shaders/index.ts:89,91,93,94`).
  - *Fix:* Define `float sq(float x) { return x * x; }` and replace all 12 `pow(expr, 2.0)` calls with `sq(expr)`.
  - *Regression Test (`src/render/dao_do/__tests__/glsl_es300_ub_7b.test.ts`):* Assert 0 `pow(..., 2.0)` calls across all `7B` shaders and every remaining `pow(base, exp)` guards `base` with `max(..., 0.0)` / `abs(...)`.
- **`RC607-P1-16` `[REG]`** — `CombatRowTracker.consumeHitWard` subtracts Qi drained (`values[9]`) from shield HP `wardLeft` (`audio/combat_row_state.ts:184`).
  - *Fix:* Subtract ONLY `soaked` (`values[7]`) from `st.wardLeft`; use `drained` (`values[9]`) only for `"absorb"` ripple feedback when `soaked === 0 && drained > 0`.
  - *Regression Test (`src/audio/__tests__/combat_row_state_wards.test.ts`):* 100-HP shield + hit `(ward_sh=20, ward_drain=90)` → `wardLeft === 80` and `"absorb"` (NOT `"shatter"`); pure-drain `(0, 40)` → `wardLeft === 80`, `"absorb"`.
- **`RC607-P1-17` `[REG]`** — `CombatRowTracker.applyWardRaise` overwrites total `wardLeft` and ignores `bar_id` / `until_w` (`audio/combat_row_state.ts:161-177`).
  - *Fix:* Track per-side active shield bars keyed by `standing:${barId}`, `sh:${bid}`, `tal:${seq}` with `{ left, cap, untilMs }`; prune expired `untilMs <= row.t_ms`, deduct `soaked` FIFO, sum live bars.
  - *Regression Test (`src/audio/__tests__/combat_row_state_wards.test.ts`):* `tal_ward(150, until=5000)` + `standing:0(40, until=-1)` at `t=1000` → `wardLeft === 190` (0 shatter); advance to `t=5100` → pruned to `40`.
- **`RC607-P1-18` `[REG]`** *(Primary `7B` + Coordinated Companion Slice in `8B`: merged `RC608-P1-28` under `IC-M4-05`)* — Double combat SFX preload blows `6 MiB` `SFX_CACHE_MAX_BYTES` LRU and evicts `ui/*` & opening cues (`audio_runtime.ts:285-296`, `sfx_loader.ts`).
  - *Fix (`7B`):* When `preloadStems` is omitted, preload only minimal `CINEMA_OPENING_STEMS` (`<= 1.2 MiB`), and exempt pinned `ui/*` stems from LRU eviction in `sfx_loader.ts`. *(Companion `8B` passes single-budget `preloadStems` and deletes `FightScreen.tsx:136`.)*
  - *Regression Test (`src/audio/__tests__/sfx_preload_budget.test.ts`):* Preload 9 `ui/*` cues + heavy tribulation mixer with explicit `preloadStems` → assert `preloadMany` called once, decoded bytes `<= SFX_CACHE_MAX_BYTES`, 0 `ui/*` evicted.

### `7B` Coordinated Companion Slice (Counted Under `8A` — Zero Double-Count)
- **Companion to `8A: RC608-P1-05` (`IC-M4-03`):** In `v2/apps/web/src/render/dao_do/dao_events.ts:214-232`, remove capture-phase `ev.stopImmediatePropagation()` on bare `D` (and verify WASD pan does not hijack shell `D` toggle when Dao Do screen expects `D` to toggle closed).

### `7B` P2 & P3 Backlog (`9 P2`, `16 P3`)

- **`RC607-P2-11` `[REG]`**: Early-return on `this.paused` in `ambience_director.ts:201-212,240-245,292-315` (`stepRotation`, `unlockPlayback`, `crossfadeTo`) and defer until `setPaused(false)`.
- **`RC607-P2-12` `[PRE]`**: Never mutate `this.lastCtx.specialEvent` in `triggerSpecialStinger` (`music_director.ts:194,284,336-355,557`); call `consumePendingFollowUp()` inside `skipTrack()`.
- **`RC607-P2-13` `[PRE]`**: In `sfx_tribulation.ts` / `sfx_mixer.ts:409-413`, match oracle `combat_sfx_mixer.gd:750-802` (boss cue replaces overlapping generic layers; keep `trib_cloud_strike_impact` reachable).
- **`RC607-P2-14` `[PRE]`**: Read `boss.backdrop_primary ?? boss.primary` and `boss.backdrop_shadow ?? boss.shadow` in `vfx_beats.ts:57-83,303-344` and forward to `fight_scene.ts:467-470`.
- **`RC607-P2-15` `[REG]`**: Add monotonic `cueEpoch` bumped on `stopAll()`/`configure()` in `audio_runtime.ts:238-277` and enforce `SFX_VOICE_CAP = 8` / `UI_VOICE_CAP = 4` in `ActiveBufferTracker`.
- **`RC607-P2-16` `[REG]`**: Normalize `ward_raise:*` via `parseWardRaiseTag(row.name)` before `resolveWardEventSpec` in `combat_cues.ts:347-350`.
- **`RC607-P2-17` `[PRE]`**: Defer `ensureGraph(true)` and initial `deck.play()` until `unlockPlayback()` on first user gesture (`audio_runtime.ts:185`, `stream_deck.ts:171`, `audio_bus_graph.ts`).
- **`RC607-P2-18` `[REG]`**: Maintain per-fighter active-status map during scan and prune cleansed auras on `row.kind === "cleanse"` (`vfx_timeline_scan.ts:182-196`).
- **`RC607-P2-19` `[REG]`**: Add `cacheEpoch` guard to `clearFlipbookCanvasCache()` (`non_combat_fx_canvas.ts:20,31,163-182,292-297`) and invoke on `NonCombatFxController` unmount/refcount-0 (`non_combat_fx.ts:511-520`).
- **`RC607-P3-09` `[PRE]`**: Apply `-4 dB` (`0.631`) pause-menu duck multiplier on `Ambience` bus (`audio_runtime.ts:320-327`, `audio_context.ts:130-136`).
- **`RC607-P3-10` `[PRE]`**: Add Chaos (`hon_don`/`chaos`) → `daodo_halo_yinyang_swirl.webp` branch in `medallion_atlas.ts:296-315`.
- **`RC607-P3-11` `[PRE]`**: Call `this.stopAwakeningPulse()` inside `disposeGraphScope()` (`dao_scene.ts:431-446`).
- **`RC607-P3-12` `[PRE]`**: Wrap each LIFO step in `try/catch` in `ResourceScope.dispose()` (`resource_scope.ts:81-93`) so all GPU resources clean up before rethrowing first error.
- **`RC607-P3-13` `[REG]`**: Call `this.hostRef?.requestRender()` after async GPU upload in `fight_scene.ts:413-417`.
- **`RC607-P3-14` `[PRE]`**: Replace raw `rgba` inset shadow with Rosewood CSS token in `MusicPlayerWidget.tsx:47`.
- **`RC607-P3-15` `[PRE]`**: Expose side-effect-free `peekAudioRuntime()` or accept `onTogglePause` in `MusicPlayerWidget.tsx:222`.
- **`RC607-P3-16` `[PRE]`**: Remove dead `FLIPBOOK_EDGE_MASK` export (`non_combat_fx_dom.ts:37`).
- **`RC607-P3-17` `[PRE]`**: Remove/honor `FlipbookDrawOptions.additive` and skip `"loading"` entries during eviction (`non_combat_fx_canvas.ts:157,205`).
- **`RC607-P3-18` `[PRE]`**: Raise `cellSpan` cap or fall back to linear scan when `cellSpan > 4` in `grid_picker.ts:61`.
- **`RC607-P3-19` `[PRE]`**: Update stale `6-segment strip` comment to `10` in `edge_mesh.ts:4,19`.
- **`RC607-P3-20` `[PRE]`**: Delete redundant `candidateFlashMs.sort` at `vfx_timeline_scan.ts:306`.
- **`RC607-P3-21` `[PRE]`**: Guard `typeof document === "undefined" || !document.hidden` in `dao_scene.ts:342`.
- **`RC607-P3-22` `[PRE]`**: Call `el.load()` in `stream_deck.ts:208` `dispose()` and track/disconnect `MediaElementAudioSourceNode` in `audio_bus_graph.ts` / `audio_engine.ts:205-218`.
- **`RC607-P3-23` `[PRE]`**: Forward `view.element ?? null` into `wayMeta.element` (`dao_do/way_graph.ts:342`; `IC-X05`).
- **`RC607-P3-24` `[PRE]`**: Sort shallow copy of `candidateTimestampsMs` inside `clampFlashEvents` (`fight/palette.ts:134-152`, apply alongside `RC607-P0-01`).

---

## 7. Lane `8A` Final Backlog (`49` Items: `2 P0, 17 P1, 20 P2, 10 P3`; `26 REG / 23 PRE`)

**Exclusive Files:** `v2/apps/web/index.html`, `src/{App.tsx,main.tsx,vite-env.d.ts,client/**,l10n/**,theme/**}`, `src/ui/{shell,hud,turn,input,outliner,components,widgets,overlays,settings,tooltip}/**` *(strictly excluding `MapFloatingLabels.tsx`, `MapLensPopover.tsx`, `MapBottomBar.tsx`, `MapContextMenu.tsx`)*.
**Mandatory Pre-Edit Splits:** Split `l10n/l10n.ts` (`574` → `reverse_lookup.ts`), `components/window_runtime.ts` (`573` → `window_cache.ts`), `hud/use_world_session.ts` (`570` → `session_mutation_queue.ts`), and `tooltip/TooltipLayer.tsx` (`567` → `tooltip_layout.ts`) BEFORE editing.

### `8A` P0 Backlog (`2` — Both With Mandatory Regression Tests)

- **`RC608-P0-01` `[REG]`** — `SettingsModal`, `TooltipLayer`, and `ToastStack` trapped inside `bgContentRef.inert` subtree during all 8 full-screen routes (`ShellWindowHosts.tsx:155-160,287-304`, `App.tsx:397,457,459,492`, `SettingsModal.tsx:45,165-177`, `TooltipLayer.tsx:435`, `ToastStack.tsx:206`; `IC-M4-03`).
  - *Fix:* Portal `SettingsModal`, `TooltipLayer`, and `ToastStack` via `createPortal(..., document.body)` (outside `bgContentRef.inert`) and raise `ToastStack` to `--ttd-z-toast: 62`.
  - *Regression Test (`v2/apps/web/tests/wave13_shell_portals.test.ts`):* Mount `ShellWindowHosts` with `activeFull = { kind: "fight" }`, open all 3 surfaces → assert `el.closest("[inert]") === null`, `SettingsModal` Close click fires, `ToastStack` z-index `> 45`.
- **`RC608-P0-03` `[PRE]`** — `glimpse_waiting` & `tribulation_reward_waiting` invisible-blocker shell softlock (`hud_overlays_helpers.ts:51-117`, `HudOverlaysMount.tsx:266-280`, `TurnControls.tsx:251`; `IC-X02`).
  - *Fix:* Consume `PendingModalPayload::WayGlimpse` & `TribulationReward` in `buildHudAlerts` to emit high-priority `severity: "blocking"` alerts jumping to `dao_do` (`"the_way"`) or `tribulation`; also handle `advanceSeason` error codes `glimpse_waiting` / `tribulation_reward_waiting` with 1-click recovery toast/alert.
  - *Regression Test (`v2/apps/web/tests/wave13_pending_blockers.test.ts`):* Feed `WayGlimpse` and `TribulationReward` payloads → assert `buildHudAlerts` emits `severity: "blocking"` alert and click navigates to `dao_do` / `tribulation`.

### `8A` P1 Backlog (`17` — All With Mandatory Regression Tests)

- **`RC608-P1-02` `[REG]`** — Electron `MessagePort` crash-recovery races, double-bind, port leak, hanging `onSimCrashed`, & clobbered recovery banner (`electron_client.ts:108-127,312-364,398-423`, `use_world_session.ts:199-287`, `shared_session.ts:457-466,524-532`; `IC-X04`). *(Pre-edit split: `session_mutation_queue.ts`.)*
  - *Fix:* Retain unconsumed `handshakeReconnectMeta` until first `setOnReconnect`; hoist `claimedHandshakePorts.has(nextPort)` unconditionally before `if (!restarted)`, add on adopt, close unmatched `restarted: true` ports; in `onSimCrashed`, close port, `rpc.failAll("transport_closed", ...)`, `rpc.closeImmediately()`, set `clientDisposed = true`; throw coded `Error` in `shared_session.ts` and preserve recovery banner on `transport_closed`.
  - *Regression Test (`tests/wave13_electron_recovery.test.ts`):* Verify deferred reconnect meta delivery, single-waiter bind on `restarted: true`, immediate `transport_closed` rejection & `isDisposed === true` on `onSimCrashed`, and preserved banner during `ensureSharedGameDataLoaded`.
- **`RC608-P1-03` `[REG]`** — `isTextInputElement()` classifies sliders/checkboxes/radios as text inputs (`input_guards.ts:31-47`, `use_shell_hotkeys.ts:154-160,202`).
  - *Fix:* Exclude `<input>` types `{"checkbox","radio","range","button","submit","reset","image","file","color","hidden"}` and remove the Escape-only workaround in `use_shell_hotkeys.ts`.
  - *Regression Test (`tests/wave13_input_guards.test.ts`):* Focus `range`/`checkbox`/`radio` → `isTextInputElement === false` & `shouldSuppressHotkey({ key: "c" }) === false`; `text` → `true`.
- **`RC608-P1-04` `[REG]`** — `Escape` in `UncontrolledTextInput` triggers `handleBlur` → `onCommit` mutation & rips focus mid-IME (`UncontrolledTextInput.tsx:145-160`, `input_guards.ts:110-134`, `OutlinerPanel.tsx:245-263`).
  - *Fix:* Set `skipNextBlurCommitRef` on `Escape` before `handleEscapeBlurFirst`; when `isImeComposingEvent(ev)` is `true`, call `onCancelComposition?.()` and return `true` WITHOUT calling `blur()`/`preventDefault()`; `OutlinerPanel` adds pins only on `Enter` / `+`.
  - *Regression Test (`tests/wave13_input_guards.test.ts`):* Press `Escape` on dirty `UncontrolledTextInput` → blurs with 0 `onCommit` calls; `Escape` with `isComposing: true` → calls `onCancelComposition` without `blur()`.
- **`RC608-P1-05` `[REG]`** *(+ `7B` companion `dao_events.ts:220` under `IC-M4-03`)* — 5 capture-phase `Escape` hijacks & `lensMenuOpen` short-circuit bypass `EscRouter`, modals, tooltips, and IME (`WindowIconRail.tsx:228-239`, `AlertRow.tsx:124-135,255`, `ObserverHudSuite.tsx:79-90,254-265`, `TitleNewGameModal.tsx:154-168`, `use_shell_hotkeys.ts:146-152`).
  - *Fix:* Delete early `if (s.lensMenuOpen)` block; remove `{ capture: true }` + unconditional `stopImmediatePropagation()` from all 4 popovers & `TitleNewGameModal`; route through `EscRouter` below modals/tooltips/text-input; reset `AlertRow` `overflowMode` to `null` when `popoverAlerts.length === 0`.
  - *Regression Test (`tests/wave13_esc_precedence.test.ts`):* Open any popover beneath `SettingsModal` / locked tooltip / text input; press `Escape` → topmost surface unwinds first, never background popover.
- **`RC608-P1-06` `[REG]`** — Full-screen open leaves `WindowHost` drawer open & non-`inert`; `F1` Wiki suspend leaves `confirmArmed: true` deadlocking `Escape` (`ShellWindowHosts.tsx:155-160,202-214,287-313`, `shell_nav_effects.ts:239-256`, `full_screen_host.ts:178-192,296-297`, `use_shell_hotkeys.ts:204,270-272,400-405`).
  - *Fix:* Shared `prepareFullScreenOpen()` closes `WindowHost`, `places_panel`, and `closeAllWindowTooltips()` across all 3 paths; make `window-host-drawer` hidden/`inert` when `activeFull !== null`; clear `confirmArmed: false` on `suspend_for_wiki` and gate `:204` with `s.fullScreenState.visible && s.fullScreenState.confirmArmed`.
  - *Regression Test (`tests/wave13_fullscreen_esc.test.ts`):* Open `Character` → open `DaoDo` (drawer closed/inert); arm confirm → `F1` Wiki → `Escape` closes Wiki cleanly with `confirmArmed === false`.
- **`RC608-P1-07` `[REG]`** — `wasm_worker.ts:307-321,390-400` `handleStep` discards `error.code` & `domainCode`, reporting domain refusals as fatal `"sim_fault"`.
  - *Fix:* Call `normalizeWasmWireError(value)` whenever `value?.kind === "error" || value?.kind === "sim_fault"` on both single-step and multi-step paths.
  - *Regression Test (`tests/wave13_wasm_errors.test.ts`):* Mock `sim.step()` returning `{ kind: "error", error: { code: "pending_event", message: "..." } }` → worker returns `error.code === "invalid_command"` & `domainCode === "pending_event"`.
- **`RC608-P1-08` `[PRE]`** — First-win reverse-EN PO lookup shadows `ZH_CORE_GLOSSARY`/`ZH_UI_DICT_*`, rendering `"Close"` as `"亲密"` (`l10n/ui_text.ts:227-236`, `l10n/l10n.ts:459-508`, `EventDialogueModal.tsx:372`). *(Pre-edit split: `l10n/reverse_lookup.ts`.)*
  - *Fix:* Check `ZH_CORE_GLOSSARY` & `ZH_UI_DICT_{A,B}` BEFORE `translateByEnglish`; exclude conflicting English homonyms in `ensureReverseEnLookup`; pass explicit `"关闭"` at `EventDialogueModal.tsx:372`.
  - *Regression Test (`tests/wave13_l10n_zh.test.ts`):* With real `en.po` + `zh_CN.po`, `trUiText("zh_CN", "Close", "Đóng") === "关闭"` and `"Companions"` === `"亲友"`.
- **`RC608-P1-09` `[PRE]`** — `l10n/text_norm.ts:238-246` missing BMP guard (`<= 0xffff`) in `composePair` (`HO601-08`).
  - *Fix:* Guard `starter <= 0xffff && m <= 0xffff` before `(starter << 16) | m`.
  - *Regression Test (`tests/wave13_l10n_zh.test.ts`):* `toNfc("\u{20041}\u{0300}") === "\u{20041}\u{0300}"` and `fold("\u{20041}\u{0300}") === "\u{20041}"`.
- **`RC608-P1-10` `[REG]`** — `useWorldSession` cross-channel mutation races & missing `"possess_npc"` in `WORLD_REPLACE_COMMANDS` (`use_world_session.ts:214-257,349-374,412-545`, `port_protocol_helpers.ts:16-26`; `IC-X04`). *(Pre-edit split: `session_mutation_queue.ts`.)*
  - *Fix:* Add `"possess_npc"` to `WORLD_REPLACE_COMMANDS`; route all mutations through one FIFO queue gated on `reconnectingRef.current`; monotonic `reconnectGenRef`; run `resetWorldCaches()` unconditionally when `info?.restarted`.
  - *Regression Test (`tests/wave13_session_queue.test.ts`):* Assert `WORLD_REPLACE_COMMANDS.has("possess_npc")`; concurrent `postCommand` + `advanceSeason` + overlapping `onReconnect` execute FIFO and pause during reconnect.
- **`RC608-P1-11` `[REG]`** — Tooltip outside-click leak, missing `onCloseAll` freeze in `App.tsx`, & infinite 2.5 s pending-tooltip flicker (`WindowTooltipPortal.tsx:224-235`, `App.tsx:507-544`, `TooltipLayer.tsx:305-309,349-358`). *(Pre-edit split: `tooltip_layout.ts`.)*
  - *Fix:* Delegate outside `mousedown` in `WindowTooltipPortal` to `chain.click(...)` + one-shot capture `click` swallow; pass required `onCloseAll` in `App.tsx`; prevent 2.5 s reopen loop on pending timeout by retaining `"Details unavailable"` or tracking dismissed source key until `mouseLeave`.
  - *Regression Test (`tests/wave13_tooltips.test.ts`):* Outside click closes locked tooltip with 0 underlying clicks; drawer switch unmounts `TooltipLayer`; pending timeout does not loop.
- **`RC608-P1-12` `[REG]`** — `window_runtime.ts:247-276` `ensureWindowClient({ autoImportWorld: true })` permanently returns disposed `PortGameClient`. *(Pre-edit split: `window_cache.ts`.)*
  - *Fix:* Clear `bootstrapPromise = null` in `finally` and reset `clientInstance = null` when `clientInstance?.isDisposed`.
  - *Regression Test (`tests/wave13_window_runtime.test.ts`):* Acquire client, dispose, call `ensureWindowClient({ autoImportWorld: true })` again → fresh non-disposed client returned.
- **`RC608-P1-13` `[REG]`** — `ObserverClockBar` `"Run Until..."` stub, phantom `ObserverDashboardView` fields (`milestones`/`sandbox_enabled`/`arcs`/`memorials`), & `"npc"` watch filter drop (`HudOverlaysMount.tsx:292-299,364-398,411-412`, `ObserverJournalOverlay.tsx:151-155,455-471`, `hud_overlays_helpers.ts:142,173`; `IC-X03`).
  - *Fix:* Implement `runUntilState` (stops on predicate match or `>= 40` seasons cap, clears on pause/step/reset); accept `person || npc` via `isPersonWatchKind`; consume typed `milestones`, `sandbox_enabled`, `arcs`, `memorials` (`ObserverWatchlistItemDto`).
  - *Regression Test (`tests/wave13_observer_overlays.test.ts`):* `Run Until (next_era)` auto-stops at season 40; `target_kind: "npc"` appears in Spotlight/Watchlist/Journal; typed `milestones`/`sandbox_enabled`/`arcs`/`memorials` render with 0 casts.
- **`RC608-P1-14` `[REG]`** — `STORY_SEED_LOCALIZED` matches `0/10` Rust story seeds & 60 ms debounced God Mode inputs execute stale targets/bypass confirm (`god_mode_catalog.ts:410-432`, `GodModeDrawer.tsx:148-152,278-316,490-493`).
  - *Fix:* Replace 8 drama-arc keys with all 10 canonical `seeds.rs` IDs (`en`/`vi`/`zh_CN`); attach `inputRef` to all 4 inputs, read `.current?.value.trim()` synchronously in `executeOp`, clear `pendingConfirmKey` immediately on input.
  - *Regression Test (`tests/wave13_god_mode.test.ts`):* All 10 `seeds.rs` IDs resolve localized non-generic banners; typing target + clicking op within `< 10 ms` uses new target and invalidates confirm key.
- **`RC608-P1-15` `[REG]`** — Sessionless `Load Save`→`Resume` stranding, phantom `playthrough_status` ending guard, orphan OPFS overwrite, & Desktop storage fallback/masked delete errors (`TitleNewGameModal.tsx:219-223`, `GameMenuOverlay.tsx:285-289,348-381`, `game_menu_storage.ts:105-128,270-312`; `IC-X03`, `IC-X04`).
  - *Fix:* Keep `title_new_game` beneath `game_menu` (`z 84 < 86`) when opening `Load Save` (close on successful load) or reopen on `Resume` when `!hasWorld`; read typed `worldQuery.data?.playthrough_status === "ended"`; never let `byte_len === 0` overwrite server metadata; make `window.ttdDesktop.*SaveSlot` strictly authoritative (zero OPFS/`localStorage` fallback) and return `{ ok, error }` from `deleteOpfsSlot`.
  - *Regression Test (`tests/wave13_save_menu.test.ts`):* No-world `Title->Load Save->Esc` returns to Title; `"ended"` disables Save/Observer/Retire; `byte_len: 0` doesn't clobber server slot; Desktop `null`/error never falls back and surfaces delete error.
- **`RC608-P1-16` `[REG]`** — `SettingsModal` Retreat Wake prefs unhydrated/uncapped/broken numeric entry & slider `draftValues` snap-back / duplicate IPC patches (`SettingsModal.tsx:106-109,253-282,302-328,410-468`; `IC-X03`).
  - *Fix:* Hydrate `retreat_wake_on_event`/`retreat_wake_on_season_cap`/`retreat_max_seasons` (`max={200}`) from `SettingsView`, keep string draft validated on blur/apply, reset in `Reset to Defaults`; retain slider `draftValues[key]` until committed value reflects or `busy` clears and deduplicate `onPointerUp`/`onKeyUp` + `onBlur` via `useRef`.
  - *Regression Test (`tests/wave13_settings_modal.test.ts`):* Persisted `(false,false,75)` hydrates; clearing & typing `"50"` never snaps to `1`; `max === 200`; `Reset to Defaults` resets Retreat Wake; slider drag + blur fires 1 patch without snap-back.
- **`RC608-P1-17` `[PRE]`** — `App.tsx:99-111` vs `143-209` `useEffect` ordering drops initial `setReducedMotion`, `setColorblind`, and `setSnapshot` before `mountMapHost` (`IC-M4-01`).
  - *Fix:* Apply initial `reducedMotion`, `colorblind`, and `snapshot` inside the mount effect immediately after `mapHostRef.current = handle` and reorder sync effects below mount.
  - *Regression Test (`tests/wave13_app_mount.test.ts`):* Mount `<App />` with `reduced_motion: true, colorblind: true, mapSnapshot` → assert `MapHostHandle` receives all 3 on initial commit.
- **`RC608-P1-18` `[REG]`** — `PlacesPanelOverlay` debounced `places-fund-input` submits stale/NaN amounts & case-sensitive `v`/`l`/`place:` parsing breaks direct opens (`PlacesPanelOverlay.tsx:100-103,167-171,197,373-375,479-486`).
  - *Fix:* Attach `inputRef` to `places-fund-input`, read `.current?.value.trim()` synchronously, reject non-finite / `<= 0` with `ERROR_NOTICE_STYLE` + `refusal`; normalize `subject.trim().replace(/^place:/i, "").toLowerCase()` and test `/^l\d+$/i`.
  - *Regression Test (`tests/wave13_places_overlay.test.ts`):* Mount with `"place:L12"` → loads `place_detail("l12")`; type `"250"` + Fund within `< 10 ms` submits `250`; `"abc"` rejected with error.

### `8A` Coordinated Companion Slices (Counted Under `7A`/`7B` — Zero Double-Count)
- **Companion to `7B: RC607-P1-12` (`IC-M4-02`):** In `shell_nav_effects.ts:88` emit `onTitleScreen: ids.includes("title_new_game")`; delete duplicate `updateAudioWorldContext` in `TopHudBar.tsx:166-177` and delete both `document.querySelector('[data-testid="overlay-title_new_game"]')` checks; consolidate sole `world.onTitleScreen = !worldLoaded` emitter in `use_shell_media.ts:188-203`.
- **Companion to `7A: RC607-P2-02` / `P2-07` / `P2-10` (`IC-M4-01`):** In `App.tsx:143-265` call `mapHostRef.current?.setLoopPaused(opaqueFullScreen || (reducedMotion && !keyPanning))`; at `App.tsx:416` pass `locale={activeLocale}` to `<MapLensPopover>`; at `ShellWindowHosts.tsx:536` key `map_context` by `${entry.id}:${entry.subject}`.

### `8A` P2 & P3 Backlog (`20 P2`, `10 P3`)

- **`RC608-P2-01` `[REG]`**: Delete 11 invisible `opacity: 0; pointer-events: auto` proxy buttons (`WindowIconRail.tsx:337-353`); thread `outlinerOpen`; add `barter`/`beasts`/`refining`/`talismans`/`tribulation`/`succession` to `OBSERVER_Z2_HIDDEN_KINDS`.
- **`RC608-P2-02` `[PRE]`**: Extend `focusEl` to `overlay-event_modal`/`overlay-perk_picker` and include `pendingLeaveDecision` in `modalOpen` (`use_shell_hotkeys.ts:161,188-197,230-239`); lift shared `wikiNavGenRef`; guard async hotkey `.then()` with `hotkeySeqRef` & modal/observer re-checks.
- **`RC608-P2-03` `[PRE]`**: Block non-`"auction"` Z6/Places/Wiki navigation in `shell_nav_effects.ts:222` while `fs.visible && fs.active?.kind === "auction"`.
- **`RC608-P2-04` `[REG]`**: Track `ids: readonly string[]` per collapsed duplicate group in `ToastStack.tsx:122-138` and dismiss all IDs together.
- **`RC608-P2-05` `[PRE]`**: Align `hud_format.ts:184-196` fallback `tu_vi_req` with `ladder.rs:117-136`.
- **`RC608-P2-06` `[REG]`**: Move `OutlinerPanel.tsx:34` to `right: 132`, localize all 7 English strings, fix `+` double-dispatch/clear, style with `.ttd-btn-compact`.
- **`RC608-P2-07` `[PRE]`**: Raise `HudOverlaysMount.tsx:347` to `--ttd-z-hud-stack: 42` and migrate all overlay/tooltip z-indices to monotonic `--ttd-z-*` tokens (`IC-M4-03`).
- **`RC608-P2-08` `[REG]`**: Separate op selection from execution in `GodModeDrawer.tsx:427-432` (`"Invoke Decree"` button); guard backdrop/close clicks on `busyCmd` across `GodModeDrawer`, `ObserverJournalOverlay`, `PlacesPanelOverlay`.
- **`RC608-P2-09` `[REG]`**: Native `{ passive: false }` wheel listener in `LineageTreeCanvas.tsx:304-308`, IME guard, `en_PSEUDO`, shared `centerOnSubject()`, symmetric pan bounds, and node `onFocus`/`onBlur` tooltips.
- **`RC608-P2-10` `[PRE]`**: Consume `PlaceDetailView.residents` (`PlaceResidentSummaryDto`, `IC-X03`) as `<EntityLink targetKind="character" />` in `PlacesPanelOverlay.tsx:434-456`; surface `province_list` fetch errors with retry (`:133`).
- **`RC608-P2-11` `[PRE]`**: Recognize `market:` in `inferWindowKindForEntity` (`window_runtime_helpers.ts:144`) and add `/i` flag to prefix stripping in `EntityLink.tsx:51`.
- **`RC608-P2-12` `[PRE]`**: Wire `aria-describedby` (`TooltipLayer.tsx:444-462`, `EntityLink.tsx:57-70`); decouple lock-ring progress from `TooltipChain.version` (`tooltip_chain.ts:152-169`); add IME guards on `TooltipLayer.tsx:182` & `HistoricalChartCanvas.tsx:460`.
- **`RC608-P2-13` `[REG]`**: Gate `perk-payload-pending` on `offers.length > 0` (`PerkPickerOverlay.tsx:225-237`); fix ARIA `radiogroup`/arrows/IME/unique `data-testid` (`PerkPickerOverlay.tsx:247,318`, `EventModalSections.tsx:190`); change `PerkPickerOverlay.tsx:154` SFX to canonical `"sfx_daodo_keystone_awaken"` (`IC-M4-02`).
- **`RC608-P2-14` `[REG]`**: Map `"arcs"`→`"arc"` (`HudOverlaysMount.tsx:419`); seq ref on `handleFollowSpotlight` + ref-merged `persistObserverAutoPause`; clear `ObserverJournalOverlay` watch/replay inputs only when `res.ok` and share `zh_CN`-capable `classifyHeadline`.
- **`RC608-P2-15` `[PRE]`**: Export reactive `useDocumentColorblind()` hook for `PerkPickerOverlay`, `TitleNewGameModal`, `ItemCardView`; clear `CompanionMaterialPicker` search DOM value on `payload` change.
- **`RC608-P2-16` `[REG]`**: Bound `viewCache` in `window_cache.ts` / `window_runtime.ts:97` with LRU eviction (`MAX_WINDOW_VIEW_CACHE_ENTRIES = 256`).
- **`RC608-P2-17` `[PRE]`**: Replace prototype `<title>` in `v2/apps/web/index.html:6` with `Ten Thousand Daos` and sync localized `document.title` in `App.tsx`.
- **`RC608-P2-18` `[REG]`**: Forward typed `WorldSummaryView.{biome,region_name,climate_band,temp_c}` in `use_shell_media.ts` (`IC-X03`) and delete all dead `Extended*View` phantom casts (`at_war`→`player_at_war`).
- **`RC608-P2-20` `[PRE]`**: Align `DEFAULT_SETTINGS` audio buses in `shared_session.ts:26-30` to `80/80/80/80/80` (`IC-X03`); add missing `zh_CN` entries for 64+ two-arg `uiText` calls in `zh_ui_dict_{a,b}.ts` + explicit `zh`/`hintZh` on `GOD_TABS` & `PERK_MECHANIC_HINTS`.
- **`RC608-P2-21` `[PRE]`**: Coordinate additive binary `Uint8Array` save-slot transfer in `game_menu_storage.ts:185-205` with `6` (`IC-X04`, preserving base64 fallback during parallel Wave 13).
- **`RC608-P3-01` `[PRE]`**: Fix `zh_ui_dict_b.ts:351` `"world supply (m)": "总供给 (M)"`, prune 35 dead dev-note keys, re-sort 42 A–M keys to part A.
- **`RC608-P3-02` `[PRE]`**: Enforce `hasMsgidPlural`, `idx <= 16`, duplicate-index rejection (`po_parser.ts:424-440`); align `l10n.t()` with `tExact()` on plural-only entries (`l10n.ts:376-415`).
- **`RC608-P3-03` `[PRE]`**: Apply `pseudoTransform` across `TurnControls.tsx`, sync `"End Turn"` fallback (`"Kết thúc mùa"`/`"结束本季"`), clean `_l10n` (`TopHudBar.tsx:147`), expose consistent `resolvedLocale` on `.po` failure (`use_shell_media.ts:177`).
- **`RC608-P3-04` `[PRE]`**: Port `"locale"`-first prefix & `>16 KiB` tail scan into `wasm_worker_helpers.ts`; tighten `isWireResponse()` (`port_protocol.ts:160-175`); drop redundant cache write (`use_view.ts:291`); fail closed on `origin === "null"` (`electron_client.ts:77`).
- **`RC608-P3-05` `[PRE]`**: Re-merge `pendingFrontendRef` deltas on drain (`use_world_session.ts:416`); drop unused `_label` in `buildStructuredPin`/`App.tsx`; import `numericProvId` + keyboard selection in `ProvinceLedgerPanel.tsx:55,161`.
- **`RC608-P3-06` `[PRE]`**: Honor `computePanelDrawerWidthPx` floor (`ShellWindowHosts.tsx:277`), place `hud-error` inside top stack (`App.tsx:426`), default `SeasonPauseBanner` to `"recap"` when `events.length === 0 && hasRecap`.
- **`RC608-P3-07` `[PRE]`**: Clamp `hoverIdx` on dataset shrink, keep 1–2 decimals on sub-integer Y-ticks, scan min/max `years`, remove named CSS color fallbacks (`HistoricalChartCanvas.tsx`, `historical_chart_helpers.ts`).
- **`RC608-P3-08` `[REG]`**: Compute compressed `.ttd2` byte length from `ttd2_base64` (`GameMenuOverlay.tsx:161`), strip `"(Vietnamese safe)"` placeholder jargon, add `Q / F2` to `HOTKEY_ROWS`, separate `Return to Title` from `Quit`, reuse `partialSettingsPatch` + warn on error in `GameMenuAudioStrip.tsx`.
- **`RC608-P3-09` `[REG]`**: Gate `PerkPickerOverlay` empty state on `query.error === null`, gate `EventDialogueModal` loading notice on `activePayload.kind === "none"`, distinguish 0-place provinces in `PlacesPanelOverlay.tsx:374`.
- **`RC608-P3-10` `[PRE]`**: Deferred v1 oracle polish (`TooltipLayer` width/`avoid_rects`/`aria-live`/`_return_focus`, `SettingsModal` extra toggles, `PlacesPanelOverlay` filters/teleport/clues, `GodModeDrawer` 6 tabs/preview/6-dial, `CompanionMaterialPicker` extra pills, `HudOverlaysMount.tsx:239` `reply.fight_id || replayId`, `HistoricalChartCanvas` 5 modes).

---

## 8. Lane `8B` Final Backlog (`27` Items: `1 P0, 13 P1, 11 P2, 2 P3`; `14 REG / 13 PRE`)

**Exclusive Files:** `v2/apps/web/src/ui/windows/{abode,beasts,character,dao_do,fight,inventory,refining,talismans,tribulation}/**`.
**Mandatory Pre-Edit Splits:** Split `FightScreen.tsx` (`594` → `use_fight_playback.ts`), `DaoDoScreen.tsx` (`588` → `use_dao_session.ts`), `FormationBoard.tsx` (`569` → `FormationPrepPanel.tsx`), `CharacterTabs.tsx` (`566` → `character_lineage.ts`), and `fight_dashboard_data.ts` (`555` → `fight_l10n.ts`) BEFORE editing.

### `8B` P0 Backlog (`1` — Mandatory Regression Test)

- **`RC608-P0-02` `[REG]`** — Direct NPC `Đạo Đồ` inspection leaves `playerPersonId === null`, bypassing `readOnly` and silently mutating the player's own `Đạo Đồ` (`DaoDoScreen.tsx:95-182`, `DaoDoSeedsBenchmarkPanel.tsx:128-131`, `character/route.tsx:300`; `IC-X05`). *(Pre-edit split: `use_dao_session.ts`.)*
  - *Fix:* Default `readOnly = true` whenever `subjectPersonId !== null` until `daoState.is_player === true` (and fetch player `person_id` alongside `subjectPersonId` as client defense-in-depth); reset `activeTab`, `activeWay`, `selectedNodeId`, `plannedRoute`, `masteryPopoverCluster`, `seedsOpen`, `benchOpen`, `glimpseModalOpen` on `subjectPersonId` switch; add `locale` to root-elements effect deps; pass `subjectPersonId` to `fetchDaoSeedPurities`.
  - *Regression Test (`v2/apps/web/tests/wave13_daodo_readonly.test.ts`):* Mount `DaoDoScreen` directly with `subject="p42"` (no prior player mount) → assert `readOnly === true`, all mutation buttons disabled, 0 mutation commands dispatched, and switching `subject` clears all selection/route/way/modal state.

### `8B` P1 Backlog (`13` — All With Mandatory Regression Tests)

- **`RC608-P1-19` `[REG]`** — `dao_do`: Pending Way Glimpse breaks story-event glimpses, leaves `Glimpse` enabled while pending, hides Way tab, & leaks `pendingGlimpseLocal` (`WayPanel.tsx:116-140,232-239`, `DaoDoScreen.tsx:125,160-210,426-429`; `IC-X02`, `IC-X05`).
  - *Fix:* Fall back to `state.pending_glimpse_way_id` when `glimpse_offers` is empty while `hasPendingGlimpse`; disable offer `Glimpse` buttons when `hasPendingGlimpse`; auto-select `"the_way"` tab on load when pending; sync `setPendingGlimpseLocal(nextPending)` after every non-`way_glimpse` command/reload.
  - *Regression Test (`tests/wave13_daodo_glimpse.test.ts`):* Load story-event `pending_way_glimpse` (no `offers` array) → opens `"the_way"`, renders Unlock for `pending_glimpse_way_id`, disables offer `Glimpse`, clears `pendingGlimpseLocal` after resolve.
- **`RC608-P1-20` `[REG]`** — `fight`: Formation prep talismans fail to clear (`invalid_kind`) & fail to hydrate across reload/preset switch (`FormationBoard.tsx:100-110,161-168,544-551`; `IC-X05`). *(Pre-edit split: `FormationPrepPanel.tsx`.)*
  - *Fix:* Match both `t.item_id === hyd || t.template_id === hyd` during hydration and verify `"Clear Prep Talismans"` dispatches both-null `set_fight_prep` on `preset_slot` and re-hydrates empty.
  - *Regression Test (`tests/wave13_fight_prep.test.ts`):* Save offense + defense prep talismans on `"foreseen"` → reopen → both re-hydrate; click Clear → succeeds and re-hydrates empty.
- **`RC608-P1-21` `[REG]`** — `beasts`: Dormant colony `"Wake & Deploy"` fails with `colony_dormant` (`InsectsTab.tsx:217-241`; `IC-X05`).
  - *Fix:* When `isDormant && !col.deployed`, dispatch `onColonyOp("set_colony_mode", col.colony_id, "combat")` instead of `"set_colony_deploy"`.
  - *Regression Test (`tests/wave13_beasts_insects.test.ts`):* Clicking `"Wake & Deploy"` on dormant colony dispatches `op: "set_colony_mode", target_id: "combat"`.
- **`RC608-P1-22` `[REG]`** — `beasts`: `InsectColonyExt` narrows `realm_index: number | null` to `?: number`, fabricating `"Qi Refining"` (`InsectsTab.tsx:24-27,142,193`; `HO601-07`).
  - *Fix:* Delete `InsectColonyExt` cast and guard `:193` with `col.realm_index !== null`.
  - *Regression Test (`tests/wave13_beasts_insects.test.ts`):* Colony with `realm_index: null` does NOT render `"Qi Refining"` / `"Luyện Khí"`.
- **`RC608-P1-23` `[REG]`** — `abode`: Rented residence misclassified as cave abode, un-housed players cannot rent, & `Leave Abode` op (`AbodeHeaderActions.tsx:56-58,116-247`, `abode/route.tsx:82-83`; `IC-X05`).
  - *Fix:* Consume typed `data.is_rented` & `data.can_leave_abode` (delete `AbodeDetailViewExt`); disable `Raise Grade` when `is_rented`; render dedicated `"Rent Residence (G#)"` (`abode_op: "take_residence"`) alongside `"Claim Abode"` when `!data.has_abode`; keep `Leave Abode` wired to `abode_op: "leave_abode"`.
  - *Regression Test (`tests/wave13_abode_rent.test.ts`):* `!has_abode` renders Claim + Rent; `is_rented` disables Raise Grade & hides cave warning; `can_leave_abode` dispatches `"leave_abode"`.
- **`RC608-P1-24` `[REG]`** — `refining` / `talismans`: `Multi End` fails `sealing_job_active`, no cancel control in Refining, selected talisman dropped, & unfiltered picker (`RefiningKilnAndNamedTab.tsx:22,287-340`, `refining/route.tsx:171-172`, `talismans/route.tsx:379-385`; `IC-X05`).
  - *Fix:* Filter `ownedTalismans` to `!reserved && !consigned && !is_phu_bao` combat talismans; add matching talisman selector in `talismans/route.tsx` passing `item_id`; route cancelling an active `seal_phu_bao` job in `RefiningKilnAndNamedTab.tsx` to `talisman_op: "cancel_sealing_job"`.
  - *Regression Test (`tests/wave13_refining_sealing.test.ts`):* Pickers exclude utility/reserved/Phù Bảo; selecting talisman #2 passes `item_id` to `multi_begin`; Cancel dispatches `talisman_op: "cancel_sealing_job"`.
- **`RC608-P1-25` `[REG]`** — `talismans`: Unslotting combat talismans impossible (phantom slot fields + guard overwrites slot `"0"`, `TalismanArsenalTab.tsx:31-38,243-258,319-367`; `IC-X05`).
  - *Fix:* Consume typed `slotted`, `slot_index`, `reserved`, `consigned`, `qty` from `TalismanItemDto`; pass real `slot_index` to `set_talisman_guard`; keep `btn-unslot-talisman-*` dispatching locked `talisman_op: "unslot_talisman"` (`IC-X05`).
  - *Regression Test (`tests/wave13_talismans_unslot.test.ts`):* Slotted talisman at `slot_index: 2` renders `btn-unslot-talisman-*`, guard change sends `slot_index: 2`, and Unslot dispatches `unslot_talisman`.
- **`RC608-P1-26` `[REG]`** — `character`: Unlearned manual scrolls fed into `set_cong_phap_slot` (`unknown_technique`) & unconditional `"second"`/`"aux:0"` slots (`CharacterCongPhapEditor.tsx:46-95`; `IC-X05`).
  - *Fix:* Delete unlearned inventory-scroll fallback (`:73-81`) and stale `cong_phap_manuals` cast; consume typed `data.known_manuals`, filter by slot kind & root usability, and render only unlocked `"second"`/`"aux:*"` slots.
  - *Regression Test (`tests/wave13_character_manuals.test.ts`):* Unslotted known Công Pháp stays selectable via `known_manuals`; unlearned inventory scrolls excluded; locked `"second"` slot hidden.
- **`RC608-P1-27` `[REG]`** — `inventory`: Bound `dao_slip` fails `way_mismatch` & `dao_an` displays broken picker for retired mechanic (`InventoryDetailPane.tsx:100-115,224-258`, `inventory_helpers.ts:154-156,183-186`; `IC-X05`).
  - *Fix:* Consume typed `item.attuned_way_id` on `dao_slip` (show bound Way read-only and dispatch `target_id: null`; show 301-Way picker only when unattuned). Delete dead `sealed_item` / `isSealedRelicCandidate` picker for retired `dao_an` and render clean retired-relic notice.
  - *Regression Test (`tests/wave13_inventory_treasures.test.ts`):* Bound `dao_slip` (`attuned_way_id: "kiem"`) shows bound Way badge and dispatches `target_id: null`; `dao_an` shows retired notice with zero sealed-relic `<select>`.
- **`RC608-P1-29` `[PRE]`** — `fight` & `dao_do` 100% hardcoded English + `AutopsyPanel` raw `<BreakdownTable>` keys + 5 `8B` capture-phase `Escape` traps (`fight/*`, `dao_do/*`, `TribulationPrepControls.tsx:96-105`). *(Pre-edit splits: `use_fight_playback.ts`, `use_dao_session.ts`, `FormationPrepPanel.tsx`, `fight_l10n.ts`.)*
  - *Fix:* Pass `l10n={getWindowL10n()}` to `<BreakdownTable>` (`AutopsyPanel.tsx:199,214`); localize all strings across `fight/*` & `dao_do/*` via `useWindowLocale()` + `uiText`/`trUiText`; guard all 5 `8B` `Escape` listeners (`WayGlimpseModal:79`, `MasteryPopover:44`, `DaoDoToolbar:132`, `DaoDoScreen:185`, `TribulationPrepControls:96`) with `!isImeComposingEvent(ev)` (preserving `keyCode === 229`), `!isTextInputActive(ev)`, and no higher-z modal/tooltip open (remove capture-phase `stopImmediatePropagation`).
  - *Regression Test (`tests/wave13_fight_daodo_l10n_esc.test.ts`):* Zero raw `fight.*` keys in `AutopsyPanel`; `vi`/`zh_CN` localized labels render; `Escape` with `isComposing: true` or covering `SettingsModal` is not swallowed.
- **`RC608-P1-30` `[REG]`** — `dao_do`: `runLiveDaoBenchmark` misclassifies `win_code === "flight"` as loss & skips `notifySharedRevision()` (`DaoDoSeedsBenchmarkPanel.tsx:204-207`).
  - *Fix:* Tally `w === "flight"` explicitly (not loss) and call `notifySharedRevision()` on completion.
  - *Regression Test (`tests/wave13_daodo_benchmark.test.ts`):* Mock `win_code: "flight"` → not counted as loss and `notifySharedRevision` invoked once.
- **`RC608-P1-31` `[PRE]`** — `beasts`: Locked eggs/broods unfiltered & `feed_item_ids` leaks non-core items past index 500 (`beasts/route.tsx:61,89-96`).
  - *Fix:* Exclude `it.bound || it.reserved || it.consigned` from `eggItems`/`broodItems` and change `:94` default from `return true` to `return false`.
  - *Regression Test (`tests/wave13_beasts_insects.test.ts`):* Bound/reserved eggs & non-core items beyond index 500 excluded from selectors.
- **`RC608-P1-32` `[REG]`** — `tribulation`: `phaCanhCount` sums `charges` across all/locked/Phù Bảo talismans instead of stack `qty` & checkbox enabled on bare attempts (`tribulation/route.tsx:194-214`, `TribulationPrepControls.tsx:216`; `IC-X05`).
  - *Fix:* Consume authoritative `data.pha_canh_count` (fallback: sum `t.qty` filtered strictly by `!t.is_phu_bao && !t.reserved && !t.consigned && template_id === "pha_canh"`). Disable `checkbox-tribulation-talisman` when no breakthrough pill is owned/selected with explanatory tooltip.
  - *Regression Test (`tests/wave13_tribulation_prep.test.ts`):* Stack of 10 `pha_canh` + 1 Phù Bảo + 1 reserved → `phaCanhCount === 10`; 0 pills selected → checkbox disabled.

### `8B` Coordinated Companion Slices (Counted Under `7B` — Zero Double-Count)
- **Companion to `7B: RC607-P0-01` (`IC-M4-04`):** In `FightScreen.tsx:385-390,456` (`use_fight_playback.ts`) & `PlaybackBar.tsx:236`, compute `effectiveSpeed = playing ? speed * currentPaceMult : 1`, pass to `fightSceneRef.current?.setPlaybackSpeed(effectiveSpeed)` and `evalFightFrame(..., { playbackSpeed: effectiveSpeed })`. *(Companion test: `v2/apps/web/tests/wave13_fight_flash_cap.test.ts`.)*
- **Companion to `7B: RC607-P1-18` (`IC-M4-05`):** In `FightScreen.tsx:118,136`, compute `preloadStems = collectFightPreloadStems(...)` once, pass `{ isTribulation, preloadStems }` to `createLiveCombatSfxMixer`, and delete duplicate `loader.preloadMany` at `:136`. *(Companion test: `v2/apps/web/tests/wave13_fight_sfx_budget.test.ts`.)*

### `8B` P2 & P3 Backlog (`11 P2`, `2 P3`)

- **`RC608-P2-22` `[REG]`**: OR OS `prefers-reduced-motion: reduce` with `settings.reduced_motion` across `FightScreen.tsx:221` and `{tribulation,abode,refining,talismans}/route.tsx`; persist `FightScreen` `Calm` toggle (`:588`; `IC-M4-04`).
- **`RC608-P2-23` `[PRE]`**: Gate `AutopsyPanel` `Rematch` on `!props.locked` (`FightScreen.tsx:554`); expand `LAY_MODES` & `GUARD_MODES` (`formation_board_helpers.ts:12,14`).
- **`RC608-P2-24` `[PRE]`**: Add `"maintain"` to `COLONY_MODES` (`InsectsTab.tsx:30`; `IC-X05`); show exact `tam_ma`/`tu_vi` natal penalties and disable Deploy/Feed/Tend/Advance when `!beast.hatched` (`BeastsTab.tsx:225-381`).
- **`RC608-P2-25` `[PRE]`**: Add `"evade"`/`"conceal"` to `VALID_UTILITY_CONTEXTS` and all 13 Rust guard rules to `GUARD_OPTIONS` (`talisman_helpers.ts:18,21`); gate Phù Bảo toggles on slotted Phù Bảo and `multi_continue` on paused job; display stack `qty` (`IC-X05`).
- **`RC608-P2-26` `[PRE]`**: Honor locked tier contract (`IC-X05`: `RefiningRecipeDto.tier` & `Command::RefiningOp.tier` stay **1-based `1..=5`**, `T${rec.tier}`; `RefiningItemDto`/`TalismanPatternDto`/`TalismanItemDto` stay **0-based `0..=4`**, render `T${tier + 1}` in `TalismanDrawCanvas.tsx:264,282`, `TalismanArsenalTab.tsx:99`, and verify `RefiningItemsTab`); remove dead `Learn` button on non-`named_forge`/alchemy rows (`RefiningRecipesTab.tsx:315-346`); drop stale `sealing_job` cast (`refining/route.tsx:172`).
- **`RC608-P2-27` `[PRE]`**: Map `"su_do"` ties to `branch = "su_mon"` (`character_lineage.ts` / `CharacterTabs.tsx:328-347`), replace `resolveTieIconUrl` with shared `resolveTieIcon`, key equipped gear by `${g.slot}:${g.item_id ?? idx}`, add `zh`/`hintZh` to `INTERACT_VERBS` (`CharacterInteractTab.tsx:379,386`).
- **`RC608-P2-28` `[PRE]`**: Gate `discard_bound` on `item.bound && item.kind.toLowerCase() === "artifact"`, disable `Pawn` on `reserved || consigned`, filter `targeted_purity` elements to owned roots (`InventoryDetailPane.tsx:183-299`); pass server-side `category` filters & paginate `>500`/`>200` inventories across `8B` windows.
- **`RC608-P2-29` `[PRE]`**: Disable `btn-way-apply-node` (`WayPanel.tsx:305`) when `!unlockedSet.has(activeWay.way_id)`.
- **`RC608-P2-30` `[PRE]`**: Clarify `"Plant Plan Herb:"` to `"Single-Plot Herb:"` in `AbodePlotsSection.tsx:127`.
- **`RC608-P2-31` `[PRE]`**: Display selected reward's name on top pending-reward banner button (`tribulation/route.tsx:349`).
- **`RC608-P2-32` `[REG]`**: Convert `v2/apps/web/src/ui/windows/fight/art_icon_set.ts` (121 CRLF lines — sole CRLF file in `v2/apps/web/`) back to LF.
- **`RC608-P3-11` `[PRE]`**: Surface warning/retry if `items_recipes.json` fails (`abode/route.tsx:87-104`); localize empty plot label when `plot.herb_id === null` (`AbodePlotsSection.tsx`).
- **`RC608-P3-12` `[PRE]`**: Remove `Math.max(8, ...)` zero-value bar floors (`abode/route.tsx:157`, `InsectsTab.tsx:143`, `TalismanDrawCanvas.tsx:297`).

---

## 9. Lane `8C` Final Backlog (`23` Items: `1 P0, 8 P1, 9 P2, 5 P3`; `15 REG / 8 PRE`)

**Exclusive Files:** `v2/apps/web/src/ui/windows/{auction,barter,character_finder,codex,economy,market,news,provinces,quests,rankings,relationships,sect,succession,wiki,world_legends}/**`, `v2/apps/web/scripts/smoke_3browser_*.mjs`.
**Mandatory Pre-Edit Split:** Split `scripts/smoke_3browser_wasm.mjs` (`598` LOC → `scripts/smoke_3browser_runner.mjs`) BEFORE editing.

### `8C` P0 Backlog (`1` — Mandatory Regression Test)

- **`RC608-P0-05` `[REG]`** — Black Market Shadow Desk mis-scoped hub check, fungible fence leak, & rounding drift (`market/route.tsx:188-201,286`, `MarketShadowDeskTab.tsx:91,209,261`; paired with `5A`/`5C` `resolve_black_market_hub`, `IC-X06`).
  - *Fix:* Key `hasShadowDesk` strictly on the viewed market (`data.has_shadow_desk`, never `playerLocationId` when viewing another market) and guard `shadow_fence_mult <= 0`; filter `eligibleFenceItems` to non-fungible items (plus flagged contraband); switch both payout quotes (`:209,:261`) to `Math.max(1, Math.floor(...))`.
  - *Regression Test (`v2/apps/web/tests/wave13_market_shadow.test.ts`):* At Y200 hubs `l35`/`l42`/`l1064`, Shadow Desk renders & fences; standing at `l42` while viewing remote `mk:s1` hides Shadow tab; fungible herbs excluded; quotes match `Math.floor`.

### `8C` P1 Backlog (`8` — All With Mandatory Regression Tests)

- **`RC608-P1-33` `[REG]`** — `market`: Cargo weight/capacity `0/0 wt` fallback & unit-weight mismatch (`0.5` vs Rust `1` / `storage = 0`, `market/route.tsx:249-250,271`, `market_helpers.ts:249-256,429`; `IC-X06`).
  - *Fix:* Match `market_eval::item_weight_unit` (`0` for `storage`/planted, `1` for all other items; `unitWeight: 1` for bulk listings) and guard `cargoVerified` against `cargo_capacity === 0` fallback.
  - *Regression Test (`tests/wave13_market_cargo.test.ts`):* Assert `computeCarryWeight` assigns `0` to `storage` and `1` to unplanted items, and live `MarketView` weights display cleanly.
- **`RC608-P1-34` `[REG]`** — `market`: `MarketDetailPane` stock-vs-price unit mismatch disables buyable stock & prints `"Need 0 more"` + skewed curve note (`MarketDetailPane.tsx:60-82,167-169,221,248-260`; `IC-X06`).
  - *Fix:* Consume typed `max_buy_qty` and `base_value_lt` (`IC-X06`), display `"Out of stock / insufficient pool"` whenever `outOfStock` (never `"Need 0 more"` when `deficit <= 0.001`), and restrict Formula G curve notes to bulk sells.
  - *Regression Test (`tests/wave13_market_detail.test.ts`):* Bulk listing with `max_buy_qty = 1` enables Buy; `max_buy_qty === 0` with ample LT displays `"Out of stock"` (never `"Need 0 more"`).
- **`RC608-P1-35` `[PRE]`** — `market`: Missing Pavilion Pawn (`pawn_item`) path for Tier-2 items & Phù Bảo Private Collector trapped in Shadow Desk (`MarketSellTab.tsx:81-86,179-188`, `MarketNetworkTabs.tsx`, `MarketShadowDeskTab.tsx:92-97`, `market/route.tsx:450-477`).
  - *Fix:* Route Tier-2 items (`artifact`/`cong_phap`/`manual`/`diagram`/`storage`/`treasure` or non-stackable `grade >= 2`) to `pawn_item` with `0.55x` appraisal quote; expose Phù Bảo Private Collector (`0.60x`, `Math.floor`) directly in `MarketSellTab` at all standard markets.
  - *Regression Test (`tests/wave13_market_sell_pawn.test.ts`):* At non-black market, Tier-2 artifact dispatches `pawn_item` (`0.55x`) and Phù Bảo Private Collector (`0.60x` `Math.floor`) renders directly in `MarketSellTab`.
- **`RC608-P1-36` `[REG]`** — `auction`: Global Claim Box sends `activeAuctionId` instead of `null` + `AuctionLiveStage` unscoped `bidDrafts`, stale input after outbid, & index key remounts (`auction/route.tsx:79-85,260-281,413-415`, `AuctionLiveStage.tsx:183-199,245-308`; `IC-X06`).
  - *Fix:* Send `auction_id: null` on `btn-auction-claim-box`; key `bidDrafts` by `${activeAuctionId}:${lot.lot_id}`, reset `spotlightLotId` on auction switch, clear lot draft after successful Bid/Proxy, and remove `:${idx}` from `<tr>` key.
  - *Regression Test (`tests/wave13_auction_stage.test.ts`):* Claim Box sends `auction_id: null`; drafts isolated per auction; NPC counter-bid updates input to new `defaultBid`; cancelling lot 0 preserves stable row keys.
- **`RC608-P1-37` `[REG]`** — `barter`: Spirit-Stone boot permanently disabled by stale `BARTER_BOOT_WIRE_SUPPORTED = false` + unsound nullable cast (`barter/route.tsx:44-58,146-148,358-373,435-441`; `HO601-07`, `HO601-13`, `IC-X06`).
  - *Fix:* Remove `BARTER_BOOT_WIRE_SUPPORTED = false`, enable `#barter-boot-input` capped to `min(maxBoot, floor(player_balance))`, add bidirectional `npc_boot_lt` toggle/input when `giveSum > takeSum`, and delete `partner_age`/`partner_realm_index` narrowing overrides.
  - *Regression Test (`tests/wave13_barter_boot.test.ts`):* Uneven barter (`give=80, take=100`) enables `barter-boot-input` and dispatches `player_boot_lt: 20`.
- **`RC608-P1-38` `[REG]`** — `relationships`: `TieCard` formats dimensionless favour as Linh Thạch currency & enables player-mutating verbs on foreign NPCs' ties (`TieCard.tsx:30-36,90-95,127,237-246,280-331`, `relationships/route.tsx:190-205`; `HO601-07`, `IC-X06`).
  - *Fix:* Format `tie.debt_strength` (`0..=100`) as dimensionless `"Favour"` and `tie.debt_lt` strictly as LT currency; pass `isSelfSubject = playerId !== null && data.person_id === playerId` into `TieCard` to hide/disable `Co-Reside`/`Call Help`/`Errand`/`Adopt Disciple` on foreign NPCs; delete `target_age` narrowing override.
  - *Regression Test (`tests/wave13_relationships_tie.test.ts`):* `debt_strength: 45, debt_lt: 0` renders `"Favour: 45"` with 0 `"LT"` text; foreign NPC `p99` hides/disables player-mutating verbs.
- **`RC608-P1-39` `[PRE]`** — `character_finder`: Stale-world freeze on simultaneous `revision` + `filterKey` change, ghost rows, unfolded watched search, broken `"Load more"`, & ignored `subject` prop (`character_finder/route.tsx:54,145-215,473`).
  - *Fix:* Soft-refresh ONLY when `revChanged && activeFilterRef.current === filterKey && loadedPagesRef.current.size > 0`; prune `rowsRef` keys `>= reply.total`; use `fold(...)` at `:212`; scan for first unloaded page in `"Load more"`; wire `useResolvedSubject("character_finder", subject)` into initial query.
  - *Regression Test (`tests/wave13_character_finder.test.ts`):* Simultaneous `revision` + `worldKey` bump loads new world; shrinking `total` prunes ghosts; `"thien"` matches `"Thiên"`; loaded `{0, 2}` loads page `1`; `subject="Nguyễn"` pre-filters.
- **`RC608-P1-40` `[REG]`** — `succession`: UI misclassifies `"sandbox"` as allowing `succeed_life` (`SuccessionActionBar.tsx:76-82,173,195,233-248`, `succession/route.tsx:71`; `IC-X06`).
  - *Fix:* Tighten `modeBlocksContinue` (`:80`) to `playthroughMode !== "continue"`, consume typed `data.playthrough_mode`, and guide sandbox players to **Finalize Sandbox Death** / **Detach to Observer**.
  - *Regression Test (`tests/wave13_succession_gates.test.ts`):* `playthrough_mode: "one_life"` and `"sandbox"` disable `Pass Mantle` & `Default Heir`; Lv 105 respects `can_retire_peacefully === false`.

### `8C` P2 & P3 Backlog (`9 P2`, `5 P3`)

- **`RC608-P2-33` `[REG]`**: Route sect-held `rel.holder_id.startsWith("s")` to `"sect"` (`WorldLegendsTabs.tsx:195`), delete `ExtendedLegendPersonDto.age?: number` (`HO601-07`), add top-40 caveat (`:219`); guard `presetLeversBySect` cache (`sect/route.tsx:127-132`) & `canAdoptDisciple` (`TieCard.tsx:149-154`).
- **`RC608-P2-34` `[PRE]`**: Replace `grade >= 3 ? 3 : ...` with `Math.max(1, Math.trunc(grade) || 1)` in `market_helpers.ts:238` so tiers 4–6 stay reachable.
- **`RC608-P2-35` `[PRE]`**: Normalize `^dao_do/node_(\d+)$`→`dao_node/$1` (`wiki_helpers.ts:111-130`, `wiki/route.tsx:161`), map `"recipe"`/`"talisman"`/`"treasure"`/`"artifact_base"`→`"item"`, scope `grandTotalCache` (`wiki/route.tsx:46`) to session revision/world epoch.
- **`RC608-P2-36` `[REG]`**: Remove silent `Math.min(effectiveAmt, 50)` clamp on Great Project Repair (`ProvinceWorksTab.tsx:167,246`); clear `armedVerb` on province switch & defer `province_detail` until `homeProvinceId` resolves (`provinces/route.tsx:100,217-249`).
- **`RC608-P2-37` `[REG]`**: Hide/disable `"Visit Board"` (`QuestCards.tsx:354-366`) when `board_id` does not match `s*`/`l*`/`v*`, use global composite `busyKey` (`quests/route.tsx:130-143,396`), render `<RichMarkupText markup={quest.objective} />` (`QuestCards.tsx:172`), consume `QuestSummaryDto.total_stages` (`IC-X06`).
- **`RC608-P2-38` `[REG]`**: Fix Y200 living-count check in `smoke_3browser_helpers.mjs:323` (`parsed?.db?.tables?.people ?? parsed?.people`, fail loudly if null), add `glimpse_waiting` & `tribulation_reward_waiting` arms to `buildBlockerResolution` (`:238-259`), add `page.on("requestfailed", ...)` in `smoke_3browser_runner.mjs` / `smoke_3browser_wasm.mjs:333` *(split first!)*.
- **`RC608-P2-39` `[REG]`**: Include `revision` from `useSimSession()` in `>500`-item pagination `useEffect` deps in `auction/route.tsx:161`, `market/route.tsx:186`, and `succession/use_succession_inventory.ts:60`.
- **`RC608-P2-40` `[REG]`**: Filter Thiên Xu Tông by `rel.sect_key !== "thien_xu" && rel.sect_id !== "s1"` (`SectActionDialogs.tsx:108-113`); gate `Challenge Head`, `Claim Succession`, and `Atone Expulsion` using Elder rank / realm / standing / `data.player_expelled` (`IC-X06`).
- **`RC608-P2-41` `[REG]`**: Render loading & error notices before empty-state text in `EconomyAuctionsTab` (`EconomySubTabs.tsx:328-345`).
- **`RC608-P3-13` `[REG]`**: Omit/clamp player `<rect>` at `playerSharePct === 0` (`economy/route.tsx:231-237`); forward `good.id` when clicking trade goods (`EconomySubTabs.tsx:111`).
- **`RC608-P3-14` `[PRE]`**: Replace `" [unlocked]"` suffix sniffing in `CodexTabs.tsx:59-64` so 100%-complete lists cannot invert to `0 / N`.
- **`RC608-P3-15` `[PRE]`**: Render `±0` when `prev_rating !== null && delta === 0` (`rankings/route.tsx:236`); delete `ExtendedRankingRowDto.age?: number` (`HO601-07`).
- **`RC608-P3-16` `[PRE]`**: Format `fire_season` as `Y# Season` (`MarketNetworkTabs.tsx:289`), use `resolveItemIcon` (`:104`), remove double `fold(folded)` (`market/route.tsx:407`).
- **`RC608-P3-17` `[PRE]`**: Delete dead `matchesNewsSubCategory` (`news_helpers.ts:46`), use `var(--ttd-text-xs)` (`news/route.tsx:283`), collapse duplicate `playGameSfx` branches (`auction/route.tsx:174-175`).
