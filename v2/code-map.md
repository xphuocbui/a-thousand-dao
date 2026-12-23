# v2 Code Map

<!-- Generated from v2/code-map.json by `python -I v2/tools/v2_check.py --sync-code-map`. Do not edit by hand. -->

Machine-readable source of truth: [`code-map.json`](code-map.json).

- **Rust workspace:** 9 lib crates + 5 thin leaves = 14 members
- **JS workspace:** 4 apps/packages
- **Active Godot systems mapped:** 30 (1 cut/parked)
- **Regenerate:** `python -I v2/tools/v2_check.py --sync-code-map`

## Rust Workspace (9 Lib Crates + 5 Thin Leaves)

| Crate | Layer | Path | Direct Deps | Owns | Godot Systems | Notes |
|---|---|---|---|---|---|---|
| `sim-core` | L0 | `v2/crates/sim-core` | — | `ids`, `table`, `ord_map`, `rng`, `gmath`, `gsort`, `breakdown`, `text_norm`, `error` | `core_foundation` | [PURE] Determinism primitives; #![forbid(unsafe_code)]; IDs never derive Ord. |
| `sim-data` | L1 | `v2/crates/sim-data` | `sim-core` | `loader`, `def_id`, `records`, `schemars` | `character`, `core_foundation`, `game_data`, `items` | [PURE] 88 active JSONs + _shard_manifest.json + Tier-2 l10n loader + census record structs; drops raw Value after typing. |
| `sim-api` | L1-edge | `v2/crates/sim-api` | `sim-core` | `command`, `views`, `previews`, `frontend_block`, `audio_cue` | `meta`, `session`, `ui_audio`, `ui_windows` | [PURE] Unconditional ts-rs v12 DTOs (~23 ViewReq, ~25 Preview, Command, FrontendBlock 9+19 keys); zero Value escape hatches. |
| `sim-rules` | L2 | `v2/crates/sim-rules` | `sim-data` | `character`, `items`, `crafting`, `dao`, `interaction_rules`, `text` | `character`, `crafting`, `cultivation`, `dao`, `dao_do`, `interaction`, `items`, `ui_l10n` | [PURE] PURE domain rules; never depends on sim-state. text/ owns headless ProseComposer and Tier-2 chronicle rendering. |
| `sim-combat` | L3 | `v2/crates/sim-combat` | `sim-rules` | `compile`, `fight`, `tribulation`, `ranking` | `combat`, `power_rankings`, `tribulation` | [PURE] PURE solver ported from native/fight_core/src/*.hpp; optional parallel feature (rayon, off by default). |
| `sim-state` | L3 | `v2/crates/sim-state` | `sim-data` | `world_db`, `ledger`, `events`, `session_state` | `character`, `economy`, `events`, `session`, `world` | Dense monotonic Table<Id, T> + 6 private eager indices + audit(); MoneyLedger is sole balance owner. |
| `sim-world` | L4 | `v2/crates/sim-world` | `sim-state`, `sim-combat` | `provinces`, `economy`, `auctions`, `sects`, `ties`, `memories`, `build_gen`, `rating_bg_compile`, `builder`, `demographics`, `pruning` | `economy`, `npc_builds`, `power_rankings`, `relationships`, `sects`, `world` | npc_memories lives here (unties legacy cycle with agency). Optional sim-economy split only if warm check > 10-15 s. |
| `sim-story` | L5 | `v2/crates/sim-story` | `sim-world` | `events`, `quests`, `interaction`, `cast_life`, `scripted`, `evergreen`, `agency` | `events`, `interaction`, `quests`, `world` | S8.3 agency takes no session.rng (ADR-0017); scripted/cast_life/event_engine consume session.rng in exact order. |
| `sim-session` | L6 | `v2/crates/sim-session` | `sim-story`, `sim-api` | `session`, `ticker`, `worldgen`, `query`, `god_mode`, `meta`, `save`, `host` | `core_foundation`, `meta`, `session`, `world` | pass_season wraps WorldTicker (T-1 ratings lag preserved); lz4_flex TTD2 saves (no binary TTDB/TKV2 decoder). |
| `sim-wasm` | leaf | `v2/edge/sim-wasm` | `sim-session` | `wasm-bindgen` | `app_bootstrap` | cdylib; wasm-bindgen = 0.2.130 ONLY here; standalone [lints]. |
| `napi-sim` | leaf | `v2/edge/napi-sim` | `sim-session` | `napi-v3-addon` | `app_bootstrap` | [excluded-default] Excluded from default-members; synchronous JS-loop SimHost; standalone [lints]. |
| `napi-steam` | leaf | `v2/edge/napi-steam` | — | `steamworks` | `app_bootstrap` | [excluded-default] ZERO sim-* deps; steamworks = 0.13.1; excluded from default-members; standalone [lints]. |
| `sim-cli` | leaf | `v2/edge/sim-cli` | `sim-session` | `headless-runner`, `oracle-driver`, `export-bindings`, `export-schemas`, `l10n-pack`, `balance-tools` | `debug_terminal` | Replaces Godot debug_terminal and Python/C++ balance drivers. |
| `sim-oracle-tests` | leaf | `v2/tests/sim-oracle-tests` | `sim-session` | `oracle`, `mutation`, `fuzz`, `soak` | `core_foundation`, `combat`, `economy`, `session`, `world` | [LOCKED] WRITE-LOCKED harness crate; requires ALLOW_LOCK_EDIT=1 to modify. |

## JS Workspace (Apps & Packages)

| Name | Kind | Path | Owns | Godot Systems | Notes |
|---|---|---|---|---|---|
| `apps/desktop` | app | `v2/apps/desktop` | `electron-main`, `sim-process`, `steam-actor`, `app-protocol`, `packaging` | `app_bootstrap` | Electron 45 main + utilityProcess (sim-process.js ~40 LOC) + napi-steam + HTTP Range app:// protocol. |
| `apps/web` | app | `v2/apps/web` | `routes`, `shell`, `render`, `audio`, `l10n`, `ime`, `theme` | `app_bootstrap`, `ui_audio`, `ui_dao_do`, `ui_fight`, `ui_l10n`, `ui_map_shell`, `ui_theme_assets`, `ui_windows` | React 19 + WebGLRenderer/GLSL + ResourceScope + streaming Web Audio + auto-routes + Unikey/EVKey IME guards. |
| `packages/bridge-types` | package | `v2/packages/bridge-types` | `src/generated` | `session` | Sole TS DTO output generated by ts-rs v12 from sim-api (CI checks git diff --exit-code). |
| `packages/game-client` | package | `v2/packages/game-client` | `GameClient`, `useView`, `worker-transport`, `message-port-transport` | `session`, `ui_map_shell` | Shared transport wrapper over Desktop MessagePort and Web WASM Worker (UTF-8 JSON bytes). |

## Active Godot System ID -> v2 Target Mapping

| Godot System ID | v2 Targets |
|---|---|
| `app_bootstrap` | `apps/desktop`, `apps/web`, `napi-sim`, `napi-steam`, `sim-wasm` |
| `character` | `sim-data`, `sim-rules`, `sim-state` |
| `combat` | `sim-combat`, `sim-oracle-tests` |
| `core_foundation` | `sim-core`, `sim-data`, `sim-oracle-tests`, `sim-session` |
| `crafting` | `sim-rules` |
| `cultivation` | `sim-rules` |
| `dao` | `sim-rules` |
| `dao_do` | `sim-rules` |
| `debug_terminal` | `sim-cli` |
| `economy` | `sim-oracle-tests`, `sim-state`, `sim-world` |
| `events` | `sim-state`, `sim-story` |
| `game_data` | `sim-data` |
| `interaction` | `sim-rules`, `sim-story` |
| `items` | `sim-data`, `sim-rules` |
| `meta` | `sim-api`, `sim-session` |
| `npc_builds` | `sim-world` |
| `power_rankings` | `sim-combat`, `sim-world` |
| `quests` | `sim-story` |
| `relationships` | `sim-world` |
| `sects` | `sim-world` |
| `session` | `packages/bridge-types`, `packages/game-client`, `sim-api`, `sim-oracle-tests`, `sim-session`, `sim-state` |
| `tribulation` | `sim-combat` |
| `ui_audio` | `apps/web`, `sim-api` |
| `ui_dao_do` | `apps/web` |
| `ui_fight` | `apps/web` |
| `ui_l10n` | `apps/web`, `sim-rules` |
| `ui_map_shell` | `apps/web`, `packages/game-client` |
| `ui_theme_assets` | `apps/web` |
| `ui_windows` | `apps/web`, `sim-api` |
| `world` | `sim-oracle-tests`, `sim-session`, `sim-state`, `sim-story`, `sim-world` |

## Cut / Parked Systems

| Godot System ID | Reason |
|---|---|
| `narrative_llm` | Parked Godot System #29 (2026-11-15); excluded from v2 per ARCHITECTURE-BLUEPRINT.md §7. |
