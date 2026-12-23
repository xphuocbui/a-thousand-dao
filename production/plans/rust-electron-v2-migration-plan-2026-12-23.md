# Ten Thousand Daos — Rust + Electron v2 Migration Master Plan (v2, Post-12-Auditor Hardening)

- **Date:** 2026-12-23
- **Revision:** v2 (integrates 12-auditor consensus P0/P1/P2 fixes, acyclic DAG, 6-wave test-first schedule, and 3 user-approved rulings)
- **Status:** Approved Blueprint — **NOT STARTED** (zero `v2/` files created yet)
- **Target Path:** `v2/` (side-by-side inside this repo; shares `../assets/` and `../design/`)
- **Frozen Reference Oracle:** Tagged Godot 4.7.1 + C++17 build **`oracle-ref-v1`** (read-only until Wave 5 cutover).

---

## 1. Executive Summary & Locked Decisions

| Decision Area | Locked Choice | Summary |
|---|---|---|
| **Simulation Core** | Pure Rust workspace (`v2/crates/*`) | **12 production crates + `sim-oracle-tests` + edge `desktop-napi`**, strictly acyclic (`sim-state` + `sim-api`; `WorldTicker` in `sim-session`). |
| **Desktop Shell** | Electron + `desktop-napi` (`napi-rs` v3 + `steamworks-rs` 0.13.1) | Steam actor pinned to Electron main thread; `sim-session` on dedicated Rust `std::thread` or `utilityProcess`. |
| **Typed Bridge** | **`ts-rs` v12** (sole DTO truth) + `bytemuck` (hot frames) | Exports to `v2/packages/bridge-types/`. **Drop `#[derive(Tsify)]` on DTO structs**; desktop hot frames via `MessageChannelMain`/`MessagePort`. |
| **UI & Rendering** | Strict TS + React + CSS HUD; imperative Three.js | `WebGPURenderer` + **WebGL2-compatible TSL subset** behind thin `SceneRenderer` interface (`WebGLRenderer` + GLSL 1-file fallback). **NOT** R3F. |
| **Audio** | Web Audio 5-bus mixer | Full live parity (music/ambience pools, LRU caches, voice caps, click-free crossfades, `CombatSfxMixer`, `MusicPlayerWidget`). |
| **Web / WASM** | `wasm-bindgen` single-threaded Web Worker | Identical JSON/UTF-8 bytes or `Serializer::json_compatible()` (no `tsify`). `SharedArrayBuffer` **Web Worker only** (COOP/COEP). |
| **Visual / DOM CI** | Headless Playwright (`--headless=new`) | Zero popping windows; screenshots, DOM/ARIA, software WebGL/WebGPU, 30-cycle leak gate. |
| **Repo Layout** | Side-by-side `v2/` reading `../assets/` & `../design/` | **`v2/.gdignore`** + **`v2/** text eol=lf`** in `.gitattributes`. Live `assets/data/`: **88 active + 147 `l10n/` (`en=53`, `vi=53`, `zh_CN=41`) + 1 `archive/` = 236 JSONs**. |
| **Scope Cuts** | Pruned to ship cleanly | Drop `#29 narrative_llm`; replace `debug_terminal` with `sim-cli` + dev command palette; split `ui_fight` **P4a / P4b**; defer Workshop UGC stack & 2.5D `MapRenderer` trait post-cutover. |

### Key Runtime Contracts (Locked)

- **Steam & Threading (`desktop-napi`):**
  - Pin `steamworks-rs` 0.13.1 actor to the Electron **main thread**.
  - Initialize before `app.whenReady()`; drive `run_callbacks()` pump; wrap every `extern "C"` callback in `catch_unwind`; call `restart_app_if_necessary`; ship **no `steam_appid.txt` in release**.
  - Run `sim-session` on a dedicated Rust `std::thread` (or Electron `utilityProcess`) so ticks never block UI or Steam callbacks.
- **Bridge & Transfer (`sim-bridge`):**
  - `ts-rs` v12 is the **sole** DTO source of truth exporting into `v2/packages/bridge-types/`.
  - **Drop `#[derive(Tsify)]` on DTO structs** to avoid `Option`/`BTreeMap`/`i64` divergence with `serde-wasm-bindgen`; WASM uses identical JSON/UTF-8 bytes or `Serializer::json_compatible()`.
  - Pack hot `bytemuck` frames with `#[repr(C)]`, `const` offset checks, and exported `FRAME_LAYOUT`. Transfer via **`MessageChannelMain`/`MessagePort`** on desktop; **ban `ipcRenderer.sendSync`**; **zero `SharedArrayBuffer` across Electron processes** (`SharedArrayBuffer` is Web/WASM Worker only with COOP/COEP headers).
- **Renderer (`SceneRenderer`):**
  - Zero compute-shader dependency for core features; pin Three.js minor version and lock the `RenderPipeline` API.
  - Keep `WebGLRenderer` + GLSL as a 1-file fallback behind `SceneRenderer` if Wave 0 leak/SwiftShader spike fails.
- **Audio (Web Audio 5-Bus Full Parity):**
  - 9 priority-weighted music pools + 5 ambience pools + bounded LRU `AudioBuffer` caches.
  - Voice caps: `8` SFX / `4` UI / `6` combat / `2+2` A/B decks.
  - Click-free `setTargetAtTime` / `linearRampToValueAtTime` crossfades and ducking + autoplay unlock.
  - `CombatSfxMixer` 4-layer stems, cooldowns, scrub-safe silence, and `MusicPlayerWidget`.

### 3 Approved User Rulings (2026-12-23)

1. **Pre-Freeze Live Bug Rulings:** Rule on [gameplay-fun-fatigue-quad-audit-2026-12-23.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/plans/gameplay-fun-fatigue-quad-audit-2026-12-23.md) items 1–4 and the live `fight_engine.hpp:3878` `dmg_more` percentage-as-share bug (401 damage records across 156 Ways, e.g. `combat_effects.json:113158`; `t23_movements_exact.json` expects ×21 for `dmg_more: 20`) **before** tagging `oracle-ref-v1`. Intentional fixes vs. frozen Godot are permitted **only** via user-signed `oracle_deviations.json`.
2. **3-Tier Combat Parity Gate (Exact-Determinism Exception):** Combat & pure formulas enforce **(a)** exact deterministic trace `<= 1e-9` (`fixed_order=true` + injected RNG), **(b)** per-effect causal delta across all **70** Dao Do effects & **379** trigger-action pairs + **633 `not_run`** skip checks, and **(c)** `±1.5%` Wilson 95% CI + KS test on `t_ms`/HP for full RNG ranking batches. World/economy RNG keeps logical parity.
3. **Living Painted Fighters Staged in Phase 4:** Split `ui_fight` into **P4a (Migration Parity Gate:** portrait-frame fighters + full playback + TSL glow VFX + replaceable fighter slot) and **P4b (Post-cutover content drop:** living painted fighters once the 5,420-image art batch & D1–D8 decisions are ready).

### Local Toolchain Inventory (Verified 2026-12-23)

- **Installed:** `rustc 1.100.1`, `cargo 1.100.1`, `node v22.19.0`, `pnpm 10.34.10`.
- **Install in Wave 0:** `rustup target add wasm32-unknown-unknown`, `cargo-nextest`, `wasm-pack`, `lld-link`/`rust-lld`, `sccache`.

---

## 2. Goal 1 — Logical Parity, Test-First Oracle & Bug-Freeze Protocol

### 2.1 Four-Tier Authority & Verified Live Repo Truth

| Tier | Source | Role & Conflict Rule |
|---:|---|---|
| **1** | **Live Godot + C++ Codebase** | **`589.5k` LOC GDScript (`347` `.gd`) + `100.4k` LOC C++ (`42` files)**; **`471` `*_test.gd` suites / `4,109+` `func test_*`** (+ `323` Python + `3` JS tests; 22 test files currently unmapped in `docs/code-map.json`). Key counts: `game_query.gd` + 10 sibling `query_*.gd` = **`42,265` LOC (`276` public queries)**; `map_screen.gd` = **`25,228` LOC**; `src/ui/windows/` = **`42` files (`22+` registered screens + overlays)**; Dao Do v5 = **`8,066` nodes / `8,933` edges / `70` effect nodes**; `combat_effects.json` = **`6,051` entries (`5,418` runnable across `379` trigger-action pairs, `633` `not_run`, `268` `approx`)**; 301-Way = **`44,599` nodes / `60,251` edges**; `fight_vfx_layer.gd` = **`15,907` LOC (`668` arts, `57` wards, `23` bosses)**. Primary truth of live behavior. |
| **2** | **GDDs (`design/gdd/*.md`), UX (`design/ux/*.md`), `assets/data/*.json`** | Design intent & rationale. Live code wins on post-GDD bugfix divergence; log the delta rather than reverting to stale docs. |
| **3** | **ADRs (`ADR-0001..0017`)** | Structural guardrails & non-negotiable invariants ONLY (not a feature inventory). |
| **4** | **Frozen Godot Build (`oracle-ref-v1`)** | Executable oracle. `oracle_diff.py` **refuses to run** if commit/DLL/`assets/data` hashes differ; always invokes Godot with `TTD_DISABLE_DATA_CACHE=1` + clean `user://`. |

**Pre-Freeze Gate:** Before Wave 0b lock, obtain user rulings on `gameplay-fun-fatigue-quad-audit-2026-12-23.md` items 1–4 + `fight_engine.hpp:3878` `dmg_more`, tag `oracle-ref-v1`, and initialize `oracle_deviations.json` (signed allowlist for every intentional behavioral fix vs. frozen Godot).

### 2.2 Streamlined Pre-Port Contracts & Suite Manifest

- **10–12 Cluster Contracts (`<= 250` lines each):** Replace 30 serial per-system specs with 10–12 crate/UI-cluster contracts under `v2/parity/<cluster>.md` (**Keep** observable behavior | **Reduce** collapsed Godot/C++ glue | **Oracle IDs**). Drafted in parallel by read-only `helium-high` readers using `python -I tools/qa/gd_index.py` (**raw whole-file reads `> 1,500` LOC forbidden**); signed off by **2–3 Domain Architects (`neon-high`)**.
- **Auto-Generated 471-File Suite Manifest (`v2/parity/coverage_summary.json`):** Maps every `*_test.gd` suite — **including the 22 currently unmapped files** — into one tag: `oracle:<pack> | ported:<test_id> | glue | dropped:<reason>`. Replaces 4,109 manual rows; Blind Opus audits **~60 random `glue`/`collapsed` rows per gate**.

### 2.3 Structural Invariants (All 17 ADRs — `ADR-0001..0017`)

| ADR | Invariant / Decision (Hardened) | `v2` Enforcement | Verification Proof |
|---|---|---|---|
| **ADR-0001** | Single deterministic combat engine | `sim-combat::fight` pure solver | 3-tier combat parity gate |
| **ADR-0002** | Isolated named random streams | `sim-core::rng::RngStreamId` | Stream-A draw perturbation leaves B unchanged |
| **ADR-0003** | Fight-based power rankings & budget | `sim-combat::ranking` (`stride=4`, `panel_share=0.65`, `rayon` feature). **Note:** live `observer_mode.json` rating budget is **`2,400`** vs. stress **`6,000`**; pin one canonical parity budget. | `AC-OG-25` overlap `>= 42/50`, contender `<= 2` strides |
| **ADR-0004** | Dao Do frozen v5 graph geometry | `sim-dao::dao_do` strict loader | `8,066` nodes / `8,933` edges / `70` effect nodes |
| **ADR-0005** | Nested, lockable tooltip layer | `apps/web/src/ui/tooltip/` (`Breakdown` DTOs) | Playwright hover/lock/escape/stack depth tests |
| **ADR-0006** | `GameSession` facade / zero UI mutation | `sim-session::{facade,query}` + typed `Command` | Acyclic DAG + React lint ban |
| **ADR-0007** | Isolated `FrontendBlock` in saves | `sim-api::FrontendBlock` — **9 top-level keys + 19 `observer_auto_pause` sub-keys** from `observer_mode.json` (resolve `watched_npc_major_bond` drift); per-field fallback decode so malformed frontend never fails sim load; Continue-mode clears only the 3 mortal keys. | Sim hash invariant across frontend edits + corruption test |
| **ADR-0008** | Provinces as first-class records | `sim-world::provinces` (`ProvinceId(u16)`, 705 / 20 regions) | Schema + economy linkage tests |
| **ADR-0009** | World-depth export fidelity | `sim-world` + `sim-data` (sects, hidden slots, secrets, sites, legendaries) | Load-time count & ref parity |
| **ADR-0010** | String externalization & `TextNorm` | `sim-core::text_norm` + `apps/web/src/l10n/`. **Strict `0 [MISSING:` / raw `{token}` on `en` + `vi`** (`8,574` keys / `53` overlays each). **`zh_CN`** (`41.5%` untranslated: `5,012` keys / `41` overlays) gated on **fallback safety, zero raw `{token}`, clean CJK fonts, zero regression vs. Godot `zh_CN`** (final gate + Beta allowlist). | `l10n` lint + Playwright locale matrix |
| **ADR-0011** | Atomic save & WorldDB persistence | `sim-session::persistence` (temp+rename, `rmp-serde` + bounded `zstd` + early Godot `TTDB`/gzip-JSON reader) | Roundtrip equality + `<= 100 ms` Y200 |
| **ADR-0012** | Data-driven config & validation | `sim-data::registry` (`Arc<GameData>`, `schema_version`, `world_data_version`) | Duplicate/missing-ref rejection + `schemars` |
| **ADR-0013** | `StatSheet`, providers & realm ladder | `sim-character::stat_sheet` (`Breakdown` + trait) | Order-independent modifier sum |
| **ADR-0014** | World scale, tick order & budget | `sim-session::ticker` — **corrected live order: `S0_auctions -> S1..S7b -> S8 -> S8.3_agency -> S8_natal_sync -> S8b_ties -> S9..S10b -> S11_prune`**; accept brief baseline dips (`~4,990`) matching frozen reference. | `soak_envelope.json` 35-check pass |
| **ADR-0015** | Single-engine native fight core | Unified `sim-combat` (zero GD+C++ boundary) | Headless ranking == interactive playback trace |
| **ADR-0016** | The Way graph loader & shared pool | `sim-dao::way` (`44,599` nodes / `60,251` edges, 301-Way) | Graph integrity + persistence roundtrip |
| **ADR-0017** | Observer, God Mode & NPC agency | `sim-session::{agency,god_mode}` (rollback snapshots) | `AC-NA-07` (`60` bootstrap, `p5>=60`, `max<=80`, `<=25%` family) |

### 2.4 Upgraded Test-First Oracle & Verification Pipeline

**Direct Headless Extractors** (NO `terminal_app.gd` hacks, NO `crawl_ui.gd` PNG hacks; drop already-fixed Dec 14 bugs from `64b8fa496`):

1. **`export_data_summary.py`** — All 88 active + 147 `l10n/` + 1 `archive/` JSONs, raw JSON duplicate-key checks, and cross-refs via [check_data_refs.py](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/qa/check_data_refs.py).
2. **`export_formula_combat_oracle.gd` (+ existing 62 `tests/parity` fixtures)** — Drives the **3-tier combat parity gate**:
   - Exact deterministic trace `<= 1e-9` (`fixed_order=true` + injected RNG).
   - Per-effect causal delta across all **70** Dao Do effects & **379** trigger-action pairs (+ **633 `not_run`** skip assertions, `extra_elements >= 0.15` conversion, `settle_talismans` draw order, `defeat_check` 4 phases).
   - `±1.5%` Wilson 95% CI + KS test on `t_ms`/HP for full RNG ranking batches.
3. **`export_oracle.gd`** — Direct `GameSession` / `GameQuery` / `MoneyLedger` driver covering all **107 UI-dispatched actions** (from `map_window_router.gd`) as **single-step transition vectors** (`pre_state -> cmd -> delta + invariants`, canonical JSON normalization) instead of brittle multi-turn RNG transcripts.
4. **`soak_envelope.json`** — All **35 pass checks** from Godot's soak report, seeded from `production/qa/evidence/grand-sim-v2/cycle15-reports/` + 1 fresh `AC-OG-25` run (`ratings=on`, `1e-5` ledger gap).
5. **`ui_contract.json`** — Structural manifest (routes, controls, strings, shortcuts generated from `map_screen.gd:2275,2543` + `crawl_ui.gd`; **zero Godot layout bounds**) + targeted Vulkan baseline PNGs from existing `capture_*.gd`.

- **Gate 0.5 Mutation Test + Targeted Track B:**
  - Re-inject **~20 already-fixed real bugs** in a scratch Godot checkout; every bug must turn the oracle red (or receive a signed exception).
  - Run **1–2 targeted Track B QA lanes** (strictly separated from porting lanes) *only* for bugs that slipped through (`oracle_mode: "match_godot" | "known_godot_bug_expect_fix"`).
- **Leak-Proof Holdout & Write Locks:**
  - Replace static in-repo `fixtures/holdout/` with **fresh seeds executed against tagged `oracle-ref-v1` Godot at each Phase Gate**.
  - Local pre-commit/CI hook blocks unauthorized edits to `sim-oracle-tests/**`, `oracle_diff.py`, `Cargo.toml` lints, and `eslint` rules (update `.github/CODEOWNERS` accordingly).
- **Layer 5 Fuzzing (`proptest` + Adversarial I/O):**
  - `MoneyLedger` conservation (incl. off-ledger auction escrow + per-lot restore + `Mode 4b` order).
  - `TieTick` 7-pass numeric `_id_key` order; `agent_phase_id` string stability + `observer_watched` non-interference; `Breakdown` order-independence; `FrontendBlock` isolation.
  - Adversarial save/JSON fuzzing: **`rmp-serde` named maps + streaming `zstd` `Read::take(MAX+1)` + custom bounded `Deserializer` + recursion depth `<= 1024`** -> `Err(SimError)`, zero panics/OOMs.
  - No-silent-skip lint enforcing `SimError::MissingEntity` on required entity lookups.
- **Layer 6 Playwright & Desktop Qualification:**
  - All **22+ registered screens + overlays** × `1280×720` & `1920×1080` × `en`/`vi` strict + `zh_CN` fallback safety.
  - Verify `EscRouter` (14 paths), `WindowHost` (20-entry history), `FullScreenHost`, nested lockable tooltips, live locale swap, 3-flash/s + `reduced_motion`.
  - 30-cycle unmount/remount JS HeapSnapshot `RenderObject` + `renderer.info.memory` (**`0` delta**).
  - Windows real-GPU RSS soak + manual Windows **Unikey/EVKey `WM_CHAR` IME** check.

---

## 3. Goal 2 — Clean Acyclic Rust Architecture

### 3.1 Strictly Acyclic Workspace DAG (12 Production Crates + `sim-oracle-tests` + Edge `desktop-napi`)

Zero cycles. `sim-core` through `sim-bridge` compile cleanly on `wasm32-unknown-unknown` with zero OS/Steam dependencies.

```mermaid
flowchart TD
    CORE["sim-core (IDs, arenas, RNG, Breakdown, TextNorm, save envelope)"]
    DATA["sim-data (shards, DefId<T>, schemars, Arc<GameData>)"]
    API["sim-api (Commands, DTOs, SimError, FrontendBlock)"]
    STATE["sim-state (WorldDB field-borrows + MutationBatch, MoneyLedger)"]
    CHAR["sim-character (pure: stats, roots, traits, beasts, cult, items, craft)"]
    DAO["sim-dao (pure: Dao Do v5, 301-Way, allocator plans)"]
    COMBAT["sim-combat (pure: fight, tribulation, rankings; rayon feature)"]
    WORLD["sim-world (passive rules: provinces, economy, sects, ties, build_gen, rating_bg_compile, build_stat_sheet)"]
    EVENTS["sim-events (event engine, quests, interaction/voice)"]
    SESSION["sim-session (WorldTicker S0..S11_prune, agency, GameSession, GameQuery, item_card, meta, persistence)"]
    BRIDGE["sim-bridge (ts-rs v12 DTOs, bytemuck + FRAME_LAYOUT, wasm-bindgen JSON)"]
    CLI["sim-cli (headless runner, oracle dumper, schemas, balance tools)"]
    ORACLE["sim-oracle-tests (LOCKED parity, mutation, fuzz & soak crate)"]
    NAPI["desktop-napi (EDGE: napi-rs v3 + steamworks-rs 0.13.1, desktop only)"]

    DATA --> CORE
    API --> CORE
    STATE --> DATA
    CHAR --> DATA
    CHAR --> API
    DAO --> DATA
    DAO --> CHAR
    DAO --> API
    COMBAT --> CHAR
    COMBAT --> DAO
    COMBAT --> API
    WORLD --> STATE
    WORLD --> CHAR
    WORLD --> DAO
    WORLD --> COMBAT
    WORLD --> API
    EVENTS --> STATE
    EVENTS --> WORLD
    EVENTS --> COMBAT
    EVENTS --> API
    SESSION --> STATE
    SESSION --> WORLD
    SESSION --> EVENTS
    SESSION --> API
    BRIDGE --> SESSION
    BRIDGE --> API
    CLI --> SESSION
    ORACLE --> SESSION
    NAPI --> BRIDGE
```

- **State & Purity Contract:** `sim-state` owns `WorldDB` (disjoint field-level borrows + `MutationBatch`) and `MoneyLedger`. `sim-api` owns Commands/DTOs/`SimError`/`FrontendBlock`. `sim-character`, `sim-dao`, and `sim-combat` are **strictly pure** (return cost/mutation plans; `rayon` gated behind `parallel` feature). `sim-world` owns passive world rules + `BuildGenerator` + `rating_bg_compile` + `build_stat_sheet`. `sim-session` composes **`WorldTicker` (`S0..S11_prune`)**, `agency`, `GameSession`, `GameQuery`, `item_card`, `meta`, and `persistence` (`rmp-serde` + bounded `zstd` + early Godot `TTDB`/gzip-JSON save reader).

### 3.2 Determinism, Persistence & Static Safety Rules

- **Typed IDs & Arenas:**
  - `slotmap::SlotMap<K, V>` / dense `Vec<T>` keyed by `PersonId(u32)`, `SectId(u16)`, `ProvinceId(u16)`, `ClanId(u16)`, `BeastId(u32)`, `ItemId(u32)`, `EventInstanceId(u32)`, `ArcId(u32)`, `DefId<T>(u32)`.
  - Zero `Rc<RefCell<...>>`. **Never serialize `DefId<T>(u32)` to disk** — persist canonical string IDs / save-local string tables; hash `agent_phase_id` on stable string IDs.
- **Hard Determinism Bans (CI `clippy.toml` + lint rules):**
  - Ban `std::collections::HashMap` — use **`IndexMap`** for iterated maps (matching `world_db.gd:42` insertion order) or `BTreeMap`, with explicit subsystem tie-break sort keys.
  - Ban `SystemTime::now`, `Instant::now`, `thread_rng` / `OsRng`, platform transcendentals (use pure-Rust `libm`), `std::fs` in `sim-*`, and wall-clock budgets (`budget_ms_override`).
  - Ban `unwrap_or_default()` on required entity lookups — return typed `SimError::MissingEntity`.
  - Enforce **2-run identical-seed hash parity across native AND `wasm32`**.
- **Workspace Lints & Native Linking:**
  - `#![forbid(unsafe_code)]` in `sim-core..sim-session` and `sim-cli`.
  - `#![deny(clippy::unwrap_used, clippy::expect_used, clippy::panic)]` in non-test sim crates.
  - Explicit `linker = "lld-link"` for `x86_64-pc-windows-msvc`.
  - `desktop-napi`: `[profile.release-node]` `panic = "unwind"`, `static_vcruntime` on Windows, and `glibc 2.17` cross-build (`--use-napi-cross` / `cargo-zigbuild`) on Linux.

### 3.3 Target `v2/` Directory Layout

```text
v2/
├── .gdignore                  # Ensures Godot 4.7.1 completely ignores v2/
├── AGENTS.md                  # Scoped agent rules, DAG, lock paths, worktree setup
├── Cargo.toml                 # Workspace root (12 prod crates + sim-oracle-tests + lints)
├── pnpm-workspace.yaml        # JS/TS monorepo (apps/web, apps/desktop, packages/bridge-types)
├── code-map.json              # Pre-registered domain folders, DTOs, docs, tests
├── code-map.md                # Auto-generated from code-map.json
├── crates/
│   ├── sim-core/              # IDs, SlotMap, RNG streams, Breakdown, TextNorm, save envelope
│   ├── sim-data/              # _shard_manifest loader, DefId interning, schemars v1
│   ├── sim-api/               # Commands, DTOs, SimError, FrontendBlock
│   ├── sim-state/             # WorldDB (disjoint borrows + MutationBatch), MoneyLedger
│   ├── sim-character/         # Pure: stats, roots, traits, beasts, cult, items, crafting
│   ├── sim-dao/               # Pure: Dao Do v5 + 301-Way + allocator plans
│   ├── sim-combat/            # Pure: fight, tribulation, rankings (rayon feature)
│   ├── sim-world/             # Provinces, economy, sects, ties, build_gen, rating_bg_compile, build_stat_sheet
│   ├── sim-events/            # Event Engine, quests, interaction/voice
│   ├── sim-session/           # WorldTicker (S0..S11_prune), agency, GameSession, GameQuery, item_card, meta, persistence
│   ├── sim-bridge/            # ts-rs v12 exporter, bytemuck + FRAME_LAYOUT, wasm-bindgen JSON
│   ├── sim-cli/               # Headless runner, oracle dumper, schemas, balance tools
│   └── sim-oracle-tests/      # LOCKED parity, mutation, fuzz & soak crate (fresh-seed holdout at gates)
├── desktop-napi/              # Edge native addon (napi-rs v3 + steamworks-rs 0.13.1)
├── packages/
│   └── bridge-types/          # Sole generated TS DTOs (ts-rs v12) + FRAME_LAYOUT
├── apps/
│   ├── desktop/               # Electron main/preload, Steam actor, MessageChannelMain, packaging
│   └── web/                   # Vite + React + strict TS + CSS + SceneRenderer (Three.js) + Web Audio + Playwright
├── parity/                    # 10–12 cluster contracts (<cluster>.md), coverage_summary.json, oracle_deviations.json
├── schemas/                   # Generated Draft 2020-12 JSON Schemas (88 active top-level DTOs)
├── benchmarks/                # Baseline vs. v2 JSON reports
└── tools/
    ├── oracle_diff.py         # Cross-engine differential runner (hash-locked to oracle-ref-v1)
    └── v2_check.py            # Fast inner-loop (<15s) & --ci gate runner
```

### 3.4 Frontend Separation

- `apps/web/src/ui/` — Strict React + TS + CSS (`data-theme="rosewood"` tokens). Routes auto-registered via `import.meta.glob` (lanes never collide on a central router). Zero Three.js imports beyond container ref mount.
- `apps/web/src/render/` — Imperative Three.js (`WebGPURenderer` + WebGL2-compatible TSL subset) behind `SceneRenderer` (`WebGLRenderer` + GLSL 1-file fallback), consuming `bytemuck` buffers via `GameClient`.
- `apps/web/src/audio/` — Web Audio 5-bus mixer driven by discrete typed `AudioCue` events.

---

## 4. Goal 3 — Streamlined Agent Indexing & Organization

| Mechanism | Concrete Contract |
|---|---|
| **`v2/AGENTS.md` + `code-map.json`** | Pre-registered domain folders, auto-generated `code-map.md`, `import.meta.glob` UI routes. Keeps parallel lanes conflict-free. |
| **Zero Bespoke Indexer** | **Drop `v2_index.py`** — use `cargo metadata` + `git grep` + `<80`-line `code-map` lookup. Mandate `python -I tools/qa/gd_index.py` for legacy files `> 1,500` LOC. |
| **Two-Speed `v2_check.py`** | **Fast inner loop (`< 15 s`):** crate-scoped `cargo check/clippy`, `tsc --noEmit`, file-size, lock-guard. **`--ci` gate mode:** `--workspace`, `wasm32`, `ts-rs` diff, `cargo deny`/`audit`, lossless data roundtrip, banned `sendSync` / `Buffer::from_external` / `Tsify`. |
| **File-Size Caps** | **`<= 800` LOC soft warn / `<= 1,200` LOC hard fail** excl. `#[cfg(test)]` (`1,500` waiver for pure DTO / match / CSS tables; generated files exempt). |
| **Parallelism & Target Pool** | **2–3 Domain Architects (`neon-high`):** Core/Combat, World/Economy, Session/Bridge/UI. **4–6 pooled Cargo target slots** (`v2/.targets/slot-{0..5}`, `CARGO_BUILD_JOBS=2`, shared `sccache` + verified `lld-link`) for Rust worktrees; up to **8–12 lanes** for read-only archeology & React/CSS UI. |

---

## 5. Goal 4 — Qualified Performance Scorecard

Godot baseline anchored on **Wave 10 clean** (`reports/rebench_w10_clean_800s.json`, Seed 11, uncontended). Stale `388 ms` synthetic bench and `64 MiB` JSON DOM figures removed.

| Metric | Godot 4.7.1 + C++ Baseline (Wave 10 Clean) | `v2` Qualified Target | Primary Lever |
|---|---:|---:|---|
| **`WorldTicker` mean / p99** | `181.49 ms` / `333.68 ms` | **`<= 10 ms` / `<= 20 ms`** | Contiguous arenas, zero GD marshaling, `DefId` arrays. |
| **800-season Soak (`ratings=off`)** | _(n/a solo)_ | **`<= 2.0 s` (1T solo)** | Pure-Rust `WorldTicker` + `IndexMap`/dense Vecs. |
| **800-season Soak (`ratings=compact`)** | _(n/a solo)_ | **`<= 5.0 s` (1T solo)** | Compact fight kernel + pruned pair sets. |
| **800-season Soak (`ratings=full-scale`)** | `322.08 s` wall | **`<= 12–15 s` solo @ `budget=6,000`** (`2,400` live & `6,000` stress reported separately w/ explicit fight-kernel budget) | `rayon` parallel rating batches + zero FFI. |
| **Y200 Save / Load** | `15.9 MiB` raw / `4.6 MiB` zstd `TTDB v2`; load `1,217 ms` | **`<= 100 ms` save / `<= 100 ms` load** | `rmp-serde` named maps + bounded `zstd`. |
| **Y1400 RSS (Headless)** | — | **`<= 300 MiB`** (`sim-cli`) | Compact `u16`/`u32` IDs, interned strings. |
| **Y1400 RSS (Desktop Tree)** | `1,637.93 MiB` (`1.60 GiB`) | **`<= 1,400 MiB`** (Electron+Chromium+GPU, post-30-cycle plateau) | Bounded LRU audio/texture pools + `.dispose()`. |
| **Render Frame Rate** | Mixed (stutters on heavy ticks) | **Locked `60 FPS` (`16.6 ms`)** | Dedicated sim thread / Worker + `MessagePort` `bytemuck`. |
| **Fast Automated Suite** | `458.4 s` (`471` GdUnit4 suites, `--jobs 8`) | **`<= 15 s`** (`cargo nextest`, unit/regression) | Native parallel runner; heavy multi-seed soak/fuzz/Playwright gated separately. |

---

## 6. Goal 5 — Pragmatic Day-1 Extensibility

- **Day-1 Essential:**
  1. **Native `_shard_manifest.json` Loader (`sim-data`):** Strict dual-existence rejection (monolith + shard folder = error), `_meta.json` + ordered `shards[]`, ignoring `l10n/` and `archive/`.
  2. **String-Persisted `DefId<T>`:** Content JSON uses string IDs; `sim-data` interns into dense `DefId<T>(u32)` at startup; saves persist canonical strings / local string table.
  3. **`schemars` v1 Schemas:** `sim-cli export-schemas` emits Draft 2020-12 JSON Schemas for all **88 active top-level raw DTOs** into `v2/schemas/`.
  4. **`base_dir` + Optional `override_dir` Seam:** Clean overlay hook for local mods/testing with zero Workshop complexity today.
  5. **Semantic CSS Custom Properties:** `data-theme="rosewood"` tokens enable theme/high-contrast mods without component forks.
- **Deferred Post-Cutover:** Full Steam Workshop UGC layered conflict/dependency resolver and 2.5D `MapRenderer` trait abstraction.

---

## 7. Complete 31-System Parity Mapping (`docs/code-map.md` -> `v2`)

| # | Legacy ID | Legacy `src/` Dirs | Key GDD / UX Docs | Target `v2` Crate / Module | Scope & Notes |
|---:|---|---|---|---|---|
| 1 | `app_bootstrap` | `src/app` | _Exempt_ (ADR-0003 D13a) | `apps/desktop` + `apps/web` + `sim-cli` | Main-thread Steam actor + dedicated sim thread / Worker. |
| 2 | `character` | `src/gameplay/character` | `character-stats`, `linh-can`, `modifiers`, `npc-traits*`, `spirit-beasts` | `sim-character::{character,stat_sheet,linh_can,traits,beasts}` | Pure stat/modifier plans + `Breakdown` (ADR-0013). |
| 3 | `combat` | `src/gameplay/combat{,/fight,/native}` | `combat*`, `modifiers`, `effects` | `sim-combat::{fight,compiler,effects,defence}` | Pure solver; 3-tier parity + `dmg_more` ruling (ADR-0001/0015). |
| 4 | `core_foundation` | `src/core{,/data,/math,/random,/save}` | `data-driven-config`, `deterministic-sim-core`, `save-load`, `localization` | `sim-core` + `sim-data` + `sim-api` | IDs, `IndexMap`, RNG (ADR-0002), `libm`, `TextNorm`, `FrontendBlock`. |
| 5 | `crafting` | `src/gameplay/crafting` | `alchemy`, `artifact-refining`, `formations`, `spirit-herbs`, `talismans` | `sim-character::crafting::{alchemy,herbs,refinery,formations,talismans}` | Pure formulas + `DefId` recipes. |
| 6 | `cultivation` | `src/gameplay/cultivation` | `canh-gioi`, `cong-phap`, `progression-edges` | `sim-character::cultivation::{ladder,cong_phap,edges}` | Pure realm ladder & bottleneck rules. |
| 7 | `dao` | `src/gameplay/dao` | `dao` | `sim-dao::way` | 301-Way (`44,599` nodes / `60,251` edges, ADR-0016). |
| 8 | `dao_do` | `src/gameplay/dao_do` | `dao-do` | `sim-dao::dao_do::{tree,mastery,side_tree,allocator}` | v5 (`8,066` nodes / `8,933` edges / `70` effects, ADR-0004). |
| 9 | `debug_terminal` | `src/debug_terminal`, `src/ui/debug` | `debug-terminal` | `sim-cli` + dev command palette | **Replaced** (no port of GD terminal UI). |
| 10 | `economy` | `src/gameplay/economy` | `market`, `regional-economy-trade`, `trade-goods` | `sim-state::ledger` + `sim-world::economy` | `MoneyLedger` (`|gap| < 1e-5`, off-ledger auction escrow). |
| 11 | `events` | `src/gameplay/events` | `event-engine` | `sim-events::engine` | Shard-ready loader (342 stories / 1,112 events). |
| 12 | `game_data` | `src/gameplay` | `data-driven-config` | `sim-data::registry` | 88 active JSONs + `base_dir`/`override_dir` + `schemars` v1. |
| 13 | `interaction` | `src/gameplay/interaction` | `npc-interaction-dialogue` | `sim-events::interaction` | Trait-driven verbs & reactive voice lines. |
| 14 | `items` | `src/gameplay/items` | `item-database` | `sim-character::items` | Dense `ItemId` plans + set-bonus providers. |
| 15 | `meta` | `src/gameplay/meta` | `achievements`, `codex-karmic-carryover`, `observer-god-mode` | `sim-session::meta` | Cross-life profile separated from run save. |
| 16 | `narrative_llm` | `src/core/llm`, `src/gameplay/narrative` | _Exempt_ (Parked #29) | **Dropped (out of scope)** | Templated narrator remains in `sim-events::interaction`. |
| 17 | `npc_builds` | `src/gameplay/build` | `npc-builds` | `sim-world::build_gen` + `::build_stat_sheet` | Legal NPC builds sharing player validation rules. |
| 18 | `power_rankings` | `src/gameplay/combat/ranking` | `power-rankings` | `sim-combat::ranking` + `sim-world::rating_bg_compile` | `rayon` feature (`2,400` live / `6,000` stress, ADR-0003). |
| 19 | `quests` | `src/gameplay/quests` | `quests` | `sim-events::quests` | Quest templates linked to Event Engine. |
| 20 | `relationships` | `src/gameplay/relationships` | `npc-relationships` | `sim-world::relationships` | Sparse ties + 7-pass numeric `_id_key` `TieTick`. |
| 21 | `sects` | `src/gameplay/sects` | `sects` | `sim-world::sects` | Treasury, diplomacy, conquest, missions, policies. |
| 22 | `session` | `src/gameplay/session` | `time-and-turn`, `save-load`, `guidance-layer`, `observer-god-mode` | `sim-session::{facade,query,ticker,agency,item_card,meta,god_mode,persistence}` | Composes `WorldTicker` `S0..S11_prune`, `276` queries, `107` actions, `rmp-serde` + `TTDB`/gzip-JSON reader (ADR-0006/0007/0011/0014/0017). |
| 23 | `tribulation` | `src/gameplay/tribulation` | `thien-kiep` | `sim-combat::tribulation` | Wave solver reusing `sim-combat`. |
| 24 | `ui_audio` | `src/ui/audio` | `music-direction`, `music-generation-process` | `apps/web/src/audio/` | Full parity: 5-bus mixer, 9 music / 5 ambience pools, `CombatSfxMixer`, `MusicPlayerWidget`. |
| 25 | `ui_dao_do` | `src/ui/dao_do` | `dao-do-view`, `dao-do`, `dao` | `apps/web/src/render/dao_do/` + `ui/dao_do/` | Three.js constellation (baked atlas/overlay labels) + inspector. |
| 26 | `ui_fight` | `src/ui/fight`, `src/ui/formations` | `fight-screen`, `diagram-editor` | `apps/web/src/render/fight/` + `ui/{fight,formations}/` | **P4a (gate):** portrait-frame + playback + TSL glow VFX + replaceable slot. **P4b (post-cutover):** living painted fighters (5,420 images, D1–D8). |
| 27 | `ui_l10n` | `src/ui/l10n`, `src/ui/input` | `localization`, `accessibility-requirements` | `apps/web/src/l10n/` + `ui/input/` | `en`/`vi` strict; `zh_CN` fallback safety + Beta allowlist; Unikey/EVKey IME. |
| 28 | `ui_map_shell` | `src/ui/{greybox,map,hud,turn,tooltip,settings}` | `hud`, `interaction-patterns`, `outliner`, `game-menu`, `observer-and-chronicle` | `apps/web/src/render/map/` + `ui/{shell,hud,outliner,tooltip,turn,settings}/` | Replaces `25,228`-LOC `map_screen.gd`; `EscRouter` (14 paths), nested lockable tooltips (ADR-0005). |
| 29 | `ui_theme_assets` | `src/ui`, `src/ui/theme`, `src/ui/portraits` | `art-bible`, `interaction-patterns` | `apps/web/src/theme/` + `ui/portraits/` | `data-theme="rosewood"` CSS vars, portraits, fallbacks. |
| 30 | `ui_windows` | `src/ui/windows`, `src/ui/widgets` | 18+ UX specs (`abode`..`wiki`) | `apps/web/src/ui/windows/*` (auto-glob lazy routes) | All **42 `src/ui/windows/*.gd` files / `22+` registered screens + overlays** generated from `map_screen.gd:2275,2543` + `crawl_ui.gd` (incl. `god_mode_drawer`, `world_legends`, `quests`, `news`, `tribulation`, `succession`, `places_panel`, `event_popup`, `character_finder`, `auction`/`barter`, etc.); `WindowHost` 20-entry history + `FullScreenHost`. |
| 31 | `world` | `src/gameplay/world` | `world-database`, `world-generation`, `living-world-tick`, `travel-map`, `provinces`, `cave-abode`, `great-projects`, `npc-agency-and-arcs` | `sim-state::world_db` + `sim-world::{builder,provinces,travel,abode,projects}` | `705` provinces; `WorldTicker` + `agency` composed in `sim-session`. |

---

## 8. Dependency Matrix & Foolproof Test-First 6-Wave Schedule

### 8.1 Dependency Matrix

| Wave | Hard Dependencies | Unblocks | Max Safe Parallel Lanes |
|---|---|---|---|
| **Wave 0 (0a + 0b)** | User bug rulings (`oracle-ref-v1`) | Waves 1–5 | 1 Tier-0 + 3–4 Tier-1 spikes/extractors + 1–2 Track B QA + read-only archeology |
| **Wave 1** | Wave 0a+0b signed (`oracle-ref-v1`, mutation test, spikes) | Wave 2 (both sim & UI) | 1 Tier-0 (`core/data/state/api/bridge`) + 2–3 Tier-1 (Electron, Web/WASM, `sim-cli`) |
| **Wave 2** | Wave 1 thin live spine running | Wave 3 | 4–6 Rust worktrees (`character`, `dao`, `combat`) + 3–4 UI/Audio/L10n lanes |
| **Wave 3** | Wave 2 (`sim-combat` 3-tier gate + shell/map live) | Wave 4 | 4–6 Rust worktrees (`world`, `events`) + 3–4 UI lanes (Fight **P4a**, Dao Do, windows batch 1) |
| **Wave 4** | Wave 3 (growing ticker + P4a/Dao Do live) | Wave 5 (Gate 2) | 3–4 Rust worktrees (`agency`, `session`, saves) + 4–6 React window lanes + Steam/WASM |
| **Wave 5** | Wave 4 Gate 2 PASS (zero mocks, 35-check 16-seed soak) | Cutover + post-cutover **P4b** | 3 Tier-1 (Playwright L6, Steam/3-browser, balance tools) + Tier-0 release audit |

### 8.2 Test-First 6-Wave Schedule

### Wave 0 — Hard Test-Freeze Barrier (`0a` Tooling & Spikes -> `0b` Oracle & Contracts)

- **Wave 0a (Tooling, Tag & Spikes):**
  - User rules on `gameplay-fun-fatigue-quad-audit-2026-12-23.md` items 1–4 + `fight_engine.hpp:3878` `dmg_more`; tag **`oracle-ref-v1`**; seed `oracle_deviations.json`.
  - Add `v2/.gdignore` and `.gitattributes` (`v2/** text eol=lf`); install `wasm32-unknown-unknown`, `cargo-nextest`, `wasm-pack`, `lld-link`/`rust-lld`, `sccache`.
  - Scaffold acyclic 13-crate workspace + `desktop-napi` + `packages/bridge-types/`.
  - Run **4 risk-killer spikes:** (1) Electron main-thread `steamworks-rs` + `catch_unwind` + overlay flags, (2) `MessageChannelMain` + `bytemuck` 10k roundtrips, (3) Playwright `--enable-unsafe-swiftshader` + `WebGPURenderer` leak test / `SceneRenderer` fallback, (4) `ts-rs` v12 + `wasm-bindgen` JSON roundtrip + `rmp-serde` bounded deserializer.
- **Wave 0b (Direct Extractors, Mutation Gate & Locks):**
  - Run `export_data_summary.py`, `export_formula_combat_oracle.gd`, `export_oracle.gd` (`107` actions), `soak_envelope.json` (`35` checks), and `ui_contract.json` + targeted Vulkan baseline PNGs.
  - Execute **Gate 0.5 mutation test** (~20 already-fixed real bugs in scratch Godot checkout — every bug turns oracle red or signed exception) + **1–2 targeted Track B QA lanes** only for slipped bugs.
  - Publish **10–12 cluster contracts** (`<= 250` lines) + auto-generated **471-file `coverage_summary.json`**.
  - Enable local hook locking `sim-oracle-tests/**`, `oracle_diff.py`, `Cargo.toml` lints, and `eslint`.
- **Exit Gate:** Spikes PASS, `oracle_diff.py` self-baseline clean, 20-bug mutation test closed, `v2_check.py --ci` green, Blind Opus Gate 0 audit PASS.

### Wave 1 — Thin Real Vertical Spine

- **Deliverables:** `sim-core`, `sim-data` (all 88 active JSONs + `_shard_manifest.json` + `schemars` v1), `sim-api`, `sim-state` (`WorldDB` skeleton + `MoneyLedger`), minimal `sim-session` + `sim-bridge` (`ts-rs` -> `packages/bridge-types/`), and live Electron (`std::thread`/`utilityProcess` + `MessagePort`) + WASM Worker clients executing 1 typed command roundtrip end-to-end.
- **Exit Gate:** `data_summary.json` 100% parity; 2-run identical-seed hash parity across native & `wasm32`; live Electron & WASM clients render real `sim-data`; `v2_check.py` inner loop `< 15 s`.

### Wave 2 — Core Mechanics + Shell/Map on Real Client

- **Rust:** `sim-character`, `sim-dao` (v5 `8,066` nodes + 301-Way `44,599` nodes), `sim-combat` (fight, tribulation, `ranking` behind `rayon`), `sim-cli` (`validate-data`, `export-schemas`, `fight-bench`).
- **Client:** `ui_map_shell` (Three.js map + HUD + outliner + `EscRouter` + nested lockable tooltips), `ui_theme_assets` (`data-theme="rosewood"`), `ui_l10n` (`en`/`vi` strict + `zh_CN` fallback safety + IME guard), `ui_audio` (full 5-bus parity).
- **Exit Gate:** **3-tier combat parity gate PASS** (`<= 1e-9` exact trace, 70 Dao Do effects + 379 trigger-action pairs + 633 `not_run`, `±1.5%` Wilson 95% CI + KS test); fresh-seed holdout PASS; `proptest` (`Breakdown` order-independence); live map shell holds `60 FPS` in Electron & WASM; Blind Opus Gate 2a audit PASS.

### Wave 3 — World/Events + Growing Ticker + Fight P4a / Dao Do / First Windows

- **Rust:** `sim-world` (705 provinces, economy/auctions, sects, ties, `build_gen`, `rating_bg_compile`, `build_stat_sheet`), `sim-events` (Event Engine, quests, interaction/voice), growing `sim-session::ticker` (`S0..S11_prune`).
- **Client:** `ui_fight` **P4a** (portrait-frame fighters + full playback + TSL glow VFX + replaceable slot + formation board), `ui_dao_do` (zoomable constellation + Way screen), first ~10 modular React windows (auto-glob lazy routes).
- **Exit Gate:** Single-step transition vectors PASS for world/economy/sect/event verbs; `MoneyLedger` escrow/per-lot/`Mode 4b` & `TieTick` 7-pass `proptest` PASS; P4a playback holds `60 FPS` + `0` memory delta over 30 mount/unmount cycles; fresh-seed holdout + Blind Opus audit PASS.

### Wave 4 — Agency + Full Session/Save + Remaining Windows + Steam/WASM Infra (Gate 2)

- **Rust:** `sim-session::{agency,item_card,meta,god_mode,persistence}` (`rmp-serde` named maps + bounded `zstd` + early Godot `TTDB`/gzip-JSON save reader).
- **Client:** All remaining windows (**42 `src/ui/windows/*.gd` files / `22+` registered screens + overlays**, `WindowHost` 20-entry history, `FullScreenHost`), `steamworks-rs` 0.13.1 wiring (Cloud on `userData/saves/`, Rich Presence, Overlay, Steam Input), Electron packaging (unpacked media/`.node`/`.dll`/`.so`, frozen `productName`, no `electron-updater` in Steam builds, `disable-renderer-backgrounding`), production WASM bundle.
- **Exit Gate (Gate 2 — Zero Mocks):** All **107 UI actions** PASS; **35-check 16-seed 800s soak PASS** (`ratings=off <= 2.0 s`, `compact <= 5.0 s`, `full-scale <= 12–15 s` @ `6,000`, `MoneyLedger |gap| < 1e-5`, `AC-OG-25`, `AC-NA-07`/`17`); Y200 save/load `<= 100 ms`; headless RSS `<= 300 MiB`; adversarial save/JSON fuzzing PASS; `coverage_summary.json` 100% mapped; fresh-seed holdout + Blind Opus audit PASS.

### Wave 5 — Full L6 Qualification, Balance Tools & Cutover

- Full Layer 6 Playwright matrix (all `22+` screens + overlays × `1280×720`/`1920×1080` × `en`/`vi` strict + `zh_CN` Beta allowlist, `0` leak delta, 3-flash/s + `reduced_motion`).
- Windows real-GPU RSS (`<= 1,400 MiB` tree) + manual **Unikey/EVKey `WM_CHAR` IME** check.
- Real Steam Client smoke + **3-browser** Web/WASM smoke (Chromium/Firefox/Safari).
- Replace legacy Python/C++ balance tools (`cast_ratings.json`, `fight_core_py.dll`, site-planner WASM) with `sim-cli` / `v2` WASM builds.
- User sign-off on parity/perf/visual report -> tag `legacy-godot-4.7.1-final` -> cutover. (**P4b** living painted fighters ship post-cutover once the 5,420-image batch & D1–D8 decisions land.)

### 8.3 Parallel & Serial Barrier Rules

| Rule | Detail |
|---|---|
| **Parallel Lanes** | **4–6 pooled Rust worktrees** (`v2/.targets/slot-{0..5}`, `CARGO_BUILD_JOBS=2`, shared `sccache` + `lld-link`); up to **8–12 lanes** for read-only archeology & React/CSS UI. Coordinated by **2–3 Domain Architects (`neon-high`)**. |
| **Serial Barriers (1 Writer)** | `v2/Cargo.toml`/`Cargo.lock`, `v2/pnpm-lock.yaml`, `sim-api`/`sim-bridge` ABI changes, `v2/parity/**` sign-offs, `v2/code-map.json`, `v2/schemas/**`, `desktop-napi` rebuilds, uncontended soak/benchmark runs. |
| **Protected Paths & Hook** | Local pre-commit/CI hook blocks unauthorized edits to `sim-oracle-tests/**`, `oracle_diff.py`, `Cargo.toml` lints, and `eslint` rules (update `.github/CODEOWNERS`). Holdout uses **fresh seeds against `oracle-ref-v1`** at gates only. |
| **External Hardware & Cap** | NVIDIA 560+ ANGLE/overlay & Safari Web/WASM require external-hardware qualification prior to release. Every gate runs 1 read-only **Blind Opus audit** (`claude-opus-5-5`, `high`, incl. ~60 random `glue`/`collapsed` manifest rows); `BLOCKING`/`P0`/`P1` need runnable proof and close in `<= 2` remediation rounds. |

---

## 9. Hardened Risk & Pitfall Register (Verified Findings)

| Risk / Pitfall | Severity | Root Cause / Failure Mode | Mandatory Day-1 Mitigation |
|---|---|---|---|
| **Live Godot Bug Lock-In** | **CRITICAL** | Blind parity freezes known bugs (`fight_engine.hpp:3878` `dmg_more` ×21 vs. share, quad-audit items 1–4) into Rust. | Resolve rulings **before** tagging `oracle-ref-v1`; track intentional fixes strictly via user-signed `oracle_deviations.json`. |
| **DAG Cycles (`world`/`session`/`combat`)** | **HIGH** | Circular deps stall compilation, break purity, and block parallel Rust lanes. | Enforce `sim-state` + `sim-api` split and compose `WorldTicker` in `sim-session`; CI checks strict topological DAG. |
| **`ts-rs` vs. `tsify` Divergence & Tuple Panics** | **HIGH** | `Option`/`BTreeMap`/`i64` differ across `tsify`/`serde-wasm-bindgen` vs. `ts-rs`; `tsify-next` is archived (`RUSTSEC-2025-0048`); tagged tuple variants panic `ts-rs` v12. | **`ts-rs` v12 is sole DTO truth** (`packages/bridge-types/`). **Drop `#[derive(Tsify)]`**; WASM uses identical JSON/UTF-8 bytes or `Serializer::json_compatible()`. Struct/unit enum variants only; explicit `i64`/`u64` wire widths. |
| **Electron Threading, `MessagePort` & V8 Cage** | **CRITICAL** | Blocking main thread stalls Steam/UI; `ipcRenderer.sendSync` deadlocks; `SharedArrayBuffer` fails across Electron processes; `Buffer::from_external` aborts V8 Memory Cage. | Dedicated Rust `std::thread` / `utilityProcess` for `sim-session`; Steam actor on main thread; **`MessageChannelMain`/`MessagePort`** transfer for `bytemuck` (`FRAME_LAYOUT`); ban `sendSync` & `Buffer::from_external`; `SAB` Web Worker only (COOP/COEP). |
| **`DefId` Save Instability & `rmp-serde` OOM** | **CRITICAL** | Persisting `DefId<T>(u32)` corrupts saves when data shifts; unbounded `zstd`/`rmp-serde` enables zip-bomb/OOM/recursion crashes. | Persist canonical string IDs / local string table only; `rmp-serde` named maps + streaming `zstd` `Read::take(MAX+1)` + custom bounded `Deserializer` + depth `<= 1024`; adversarial fuzz gate. |
| **`WebGPURenderer` Leaks (`#32409`/`#35901`) & Chrome 137+ SwiftShader** | **HIGH** | Active Three.js `WebGPURenderer` leak bugs (`#32409`, `#35901`) and removed implicit SwiftShader fallback break CI/VRAM. | WebGL2-compatible TSL subset (zero compute shader dep), pinned minor + locked `RenderPipeline` behind **`SceneRenderer`** (1-file `WebGLRenderer` + GLSL fallback); `--enable-unsafe-swiftshader` in Playwright; 30-cycle `0` delta `RenderObject` + `renderer.info.memory` gate. |
| **`troika-three-text` Draw-Call Trap** | **HIGH** | Per-node text meshes on Dao Do (`8,066` nodes) or map (`705` provinces) tank FPS. | Baked MSDF/canvas atlas `InstancedMesh` or projected HTML/CSS overlay labels. |
| **`zh_CN` 41.5% Gap & Unikey/EVKey `WM_CHAR`** | **HIGH** | Failing `zh_CN` on strict `0 [MISSING:` blocks release; Electron IME swallows/duplicates Vietnamese diacritics. | Strict `en`/`vi`; `zh_CN` gated on fallback safety, zero raw `{token}`, CJK font rendering, zero regression (Beta allowlist). Manual Windows Unikey/EVKey `WM_CHAR` check in Wave 5. |
| **`EscRouter` / `WindowHost` Drift** | **MEDIUM** | Missing Escape precedence (`14` paths) or history (`20` entries) breaks keyboard UX across `42` window files. | Contracted in `ui_contract.json`; verified by Playwright keyboard matrix in Wave 3–5. |
| **Steamworks Packaging & Runtime Traps** | **CRITICAL** | `steam_appid.txt` in release breaks launch; missing `restart_app_if_necessary` / `catch_unwind` aborts Electron; Linux rpath failures; `--in-process-gpu` crashes if enabled unconditionally; Proton blank Cloud write; `app.asar` breaks 1 MB delta patches; `navigator.getGamepads()` broken on Deck. | No `steam_appid.txt` in release; `restart_app_if_necessary` + `catch_unwind` on `extern "C"` + rpath check; **opt-in** `--in-process-gpu` compatibility toggle; init before `app.whenReady()`; Cloud on `userData/saves/` only; unpack media/`.node`/`.dll`/`.so`; frozen `productName`; no `electron-updater`; `disable-renderer-backgrounding`; Steam Input via Rust. |
| **Agent Overfitting, Test-Weakening & Lock Contention** | **HIGH** | Hardcoding static holdouts, loosening assertions, god-files, or Cargo lock deadlocks. | Fresh-seed gate holdout vs. `oracle-ref-v1`; local hook locking `sim-oracle-tests/**`/`oracle_diff.py`/`Cargo.toml` lints/`eslint`; `<= 800`/`1,200` LOC cap; 4–6 pooled `v2/.targets/slot-{0..5}` + `sccache` + `lld-link`. |

---

## 10. Not Started — Wave 0 Kickoff Checklist

> **Current Status:** Plan only — **NOT STARTED**. Zero `v2/` files, crates, specs, or configs exist, and no Godot/C++/`assets/`/`design/` files have been touched.

1. **Pre-freeze rulings & tag (Wave 0a):** Record user rulings on `gameplay-fun-fatigue-quad-audit-2026-12-23.md` items 1–4 + `fight_engine.hpp:3878` `dmg_more`; tag **`oracle-ref-v1`**; seed `oracle_deviations.json`.
2. **Repo guards & toolchain:** Add `v2/.gdignore` and `v2/** text eol=lf` in `.gitattributes`; install `wasm32-unknown-unknown`, `cargo-nextest`, `wasm-pack`, `lld-link`/`rust-lld`, `sccache`.
3. **Scaffold & Wave 0a spikes:** Create acyclic 13-crate workspace + `desktop-napi` + `packages/bridge-types/`; `v2/AGENTS.md`, `v2/code-map.json`, `v2/tools/v2_check.py`; run all 4 spikes (`desktop-napi`/Steam main-thread, `MessageChannelMain` `bytemuck`, Playwright SwiftShader + `WebGPURenderer` leak/`SceneRenderer`, `ts-rs` v12 + WASM JSON + bounded `rmp-serde`).
4. **Direct extractors & mutation gate (Wave 0b):** Run `export_data_summary.py`, `export_formula_combat_oracle.gd`, `export_oracle.gd` (`107` actions), `soak_envelope.json` (`35` checks), `ui_contract.json`; run **20-bug mutation test** + 1–2 targeted Track B QA lanes for any slips; draft 10–12 cluster contracts + 471-suite `coverage_summary.json`; enable local lock hook + `.github/CODEOWNERS` update.
5. **Blind Opus Gate 0 audit** -> sign off before opening Wave 1 thin live spine.
