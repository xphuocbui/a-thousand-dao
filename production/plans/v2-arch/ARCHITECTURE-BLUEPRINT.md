# Ten Thousand Daos — v2 Canonical Architecture Blueprint (Post-Debate)

- **Date:** 2026-12-23 · **Status:** LOCKED (5-Agent Review Debate: 3× Neon XHigh + 2× Opus 5.6 High)
- **Target Implementers:** `gemini-helium-xhigh` parallel lanes, Waves 0–5 (no mocks, zero unverified claims)
- **Reference Oracle:** Pinned read-only worktree `../my-game-oracle` at tag `oracle-ref-v1` (pre-tag checklist **APPROVED by user (2026-12-23)**, §5.1)
- **Supersedes:** All individual proposals (`proposal-opus-1.md`, `proposal-opus-2.md`, `proposal-neon-3.md`) and baseline `rust-electron-v2-migration-plan-2026-12-23.md`

---

## 0. Corrections Locked vs. Baseline Plan

| # | Baseline Plan Said | Verified Live Truth | Locked Blueprint Ruling |
|---:|---|---|---|
| C1 | 107 UI actions | **164** router actions (`107` `_ACT_*` + `57` `match` arms, `map_window_router.gd:679-853`) + **7** `TurnController` verbs + **25** `god_mode_op` + direct `session.run` sites | Auto-scan all into `parity/actions.json` (§5.2) |
| C2 | Tick starts at `S0_auctions` | `WorldTicker.tick` starts at `S1`; auction resolve runs in `GameSession._pass_season` **before** `season += 1` (`game_session.gd:1548`) | Session pipeline wraps `WorldTicker` (§2.5) |
| C3 | Silent on ratings lag | `_roll_ratings()` runs before tick; `_start_ratings()` after — **T−1 lag** is live behavior | Preserved as deterministic rule (§2.5) |
| C4 | `steamworks-rs` 0.13.1 | Crates.io name is **`steamworks`** (`=0.13.1`) | Pinned in `edge/napi-steam` only (§1.2) |
| C5 | Bounded `zstd` saves | C-backed `zstd` fails on `wasm32` (needs clang) | **`lz4_flex`** `TTD2` everywhere; **NO** in-app binary `TTDB`/`TKV2` decoder (`ruzstd`/`flate2`) inside `v2` (§2.6, LOCKED 2026-12-23) |
| C6 | `lld-link` | Not on PATH; toolchain-bundled **`rust-lld`** links MSVC + WASM cleanly | `linker = "rust-lld"` (§1.3) |
| C7 | `slotmap` arenas | IDs are monotonic, never reused, persisted (`p15659`, `i65879`); reuse breaks insertion order | Dense monotonic **`Table<Id, T>`** (§2.2) |
| C8 | Latest TypeScript | `typescript-eslint` requires `<6.1.0` | Pin **`typescript = "6.0.3"`** (§1.4) |
| C9 | 401 `dmg_more` / 156 Ways | Audit counts **623 nodes / 189 Ways** over 7 modifiers; raw values `>= 1` include legit shares | Explicit per-record rule-text list (§5.1) |
| C10 | L10n purely in TS | Headless soak gates invoke `Loc.render_chronicle` (`phase4_gate2_soak.gd:3626`) | Tier-2/prose in **`sim-rules::text`**; Tier-1 UI `.po` in TS (§4.4) |

---

## 1. Workspace, Toolchain & 9-Library Acyclic DAG

### 1.1 Exact DAG (9 Library Crates + 5 Thin Leaves = 14 Members, ONE `Cargo.lock`)

```mermaid
flowchart TD
    CORE["L0: sim-core (IDs, Table, OrdMap, Pcg32, gmath, gsort, Breakdown+TS, TextNorm, SimError)"]
    DATA["L1: sim-data (88 JSONs, shards, l10n, DefId, census record structs)"]
    API["L1-edge: sim-api (Command, ~23 ViewReq, ~25 Preview, FrontendBlock, AudioCue, ts-rs)"]
    RULES["L2: sim-rules [PURE] (character, items, crafting, dao, interaction_rules, text)"]
    COMBAT["L3: sim-combat [PURE] (compile, fight, tribulation, ranking; opt rayon)"]
    STATE["L3: sim-state (WorldDb, living, MoneyLedger, event flags/followups, SessionState)"]
    WORLD["L4: sim-world (provinces, economy, auctions, sects, ties, memories, build_gen, builder, pruning)"]
    STORY["L5: sim-story (events, quests, interaction, cast_life, scripted, evergreen, agency)"]
    SESSION["L6: sim-session (GameSession, pass_season, worldgen, query, god_mode, meta, save, SimHost)"]
    WASM["leaf: edge/sim-wasm (cdylib, wasm-bindgen)"]
    NSIM["leaf: edge/napi-sim (excluded default-members, napi v3)"]
    NSTEAM["leaf: edge/napi-steam (excluded default-members, steamworks, ZERO sim-* deps)"]
    CLI["leaf: edge/sim-cli"]
    ORACLE["leaf: tests/sim-oracle-tests (LOCKED)"]

    DATA --> CORE
    API --> CORE
    RULES --> DATA
    COMBAT --> RULES
    STATE --> DATA
    WORLD --> STATE
    WORLD --> COMBAT
    STORY --> WORLD
    SESSION --> STORY
    SESSION --> API
    WASM --> SESSION
    NSIM --> SESSION
    CLI --> SESSION
    ORACLE --> SESSION
```

| Layer | Crate | Direct Deps | Owns (Disjoint Lane Folders) |
|---:|---|---|---|
| L0 | `sim-core` | — | `ids`, `table` (`Table<Id, T>`), `ord_map` (`OrdMap`), `rng` (`Pcg32`, keyed FNV-1a), `gmath` (`libm`), `gsort`, `breakdown` (derives `TS`), `text_norm`, `error` (`SimError`) |
| L1 | `sim-data` | `sim-core` | `loader` (88 active JSONs + `_shard_manifest.json` + Tier-2 `l10n/`), `def_id` (`DefId<T>`), `records/` (plain persisted structs from `state_census.json`; drop raw `Value` after typing), `schemars` export |
| L2 | `sim-rules` **(PURE)** | `sim-data` | `character/`, `items/`, `crafting/`, `dao/` (8,066-node v5 + side-trees + op-capped allocator + 44,599-node 301-Way), `interaction_rules/` (pure math), `text/` (headless `ProseComposer` + Tier-2 chronicle renderer). Free functions (`stats::build(&Person, &[ModSource])`, no trait bloat) |
| L3 | `sim-combat` **(PURE)** | `sim-rules` | `compile/`, `fight/`, `tribulation/`, `ranking/` (optional `parallel` feature → `rayon`) |
| L3 | `sim-state` | `sim-data` | `world_db/` (dense `Table<Id, T>`s, explicit `living` order, private indexed fields + setters + `audit()`), `ledger/` (`MoneyLedger` sole balance owner, `hold_fee`/`release_fee`, `migrate_player`), `events/` (flags/follow-ups), `session_state/` |
| L4 | `sim-world` | `sim-state`, `sim-combat` | `provinces/`, `economy/`, `auctions/`, `sects/`, `ties/` (7-pass numeric `_id_key`), `memories/`, `build_gen/`, `rating_bg_compile/`, `builder/`, `demographics/`, `pruning/` *(split `sim-economy` ONLY if warm `cargo check` > 10–15 s at Wave 3)* |
| L5 | `sim-story` | `sim-world` | `events/` (342 stories / 1,112 events), `quests/`, `interaction/` (verbs), `cast_life/`, `scripted/`, `evergreen/`, `agency/` (S8.3 arcs/milestones/`dynamic_ages`, no `session.rng`) |
| L1-edge | `sim-api` | `sim-core` | `command` (typed variants only), ~23 `ViewReq`s + ~25 `Preview`s + DTOs (one view per window, zero `Value` escape hatches), `frontend_block` (9 + 19 keys), `audio_cue`; unconditional `ts-rs` v12 |
| L6 | `sim-session` | `sim-story`, `sim-api` | `session` (`GameSession`), `ticker` (`pass_season(Mode)` + `_pass_world_only_season`), `worldgen`, `query/` (`&self` free functions, 100% `query_map.json`), `god_mode`, `meta`, `save/` (`lz4_flex`+`rmp-serde` + Wave 1 JSON loader), `host` (bytes-in/bytes-out `SimHost`) |
| leaf | `edge/sim-wasm` | `sim-session` | `wasm-bindgen = "=0.2.130"` ONLY here (`cdylib`) |
| leaf | `edge/napi-sim` | `sim-session` | `napi` v3 addon (excluded from `default-members`, standalone `[lints]`) |
| leaf | `edge/napi-steam` | *(none)* | `steamworks = "=0.13.1"`, **zero `sim-*` deps** (excluded from `default-members`, standalone `[lints]`) |
| leaf | `edge/sim-cli` | `sim-session` | Headless runner, oracle driver, `export-bindings`, `export-schemas`, `l10n-pack`, balance tools |
| leaf | `tests/sim-oracle-tests` | `sim-session` | Locked oracle, mutation, fuzz, and soak tests |

**4 Legacy Cycle Knots Untied by Placement:**
1. `npc_memories` (written by `relationships`, `sects`, S2) → lives in **`sim-world::memories`**, not `sim-story::agency`.
2. `event_store` flags & follow-ups (used by items, cast life, world cycles) → storage in **`sim-state::events`**; `cast_life`, `scripted`, `evergreen` move into **`sim-story`**.
3. `InteractionRules` splits → pure formulas in **`sim-rules::interaction_rules`**, verbs in **`sim-story::interaction`**.
4. `world_builder` starts `NpcArcEngine` → **`sim-session::worldgen`** composes `sim-world::builder` then `sim-story::agency`.

**DAG Enforcement (No `dag.toml` Ceremony):** Lock crate `Cargo.toml` manifests via pre-commit/CI hook and keep **one unit test** parsing `cargo metadata` to assert: `sim-rules` and `sim-combat` never depend on `sim-state`; no crate below `sim-session` depends on `sim-api`; `edge/napi-steam` has zero `sim-*` deps.

### 1.2 `v2/Cargo.toml` (Pinned, Single Lockfile)

```toml
[workspace]
resolver = "3"
members = ["crates/*", "edge/sim-wasm", "edge/napi-sim", "edge/napi-steam", "edge/sim-cli", "tests/sim-oracle-tests"]
default-members = ["crates/*", "edge/sim-wasm", "edge/sim-cli", "tests/sim-oracle-tests"]

[workspace.package]
edition = "2024"
rust-version = "1.95"
publish = false

[workspace.dependencies]
serde = { version = "=1.0.230", features = ["derive"] }
serde_json = { version = "=1.0.157", features = ["float_roundtrip"] }
rmp-serde = "=1.3.1"
lz4_flex = { version = "=0.14.2", default-features = false, features = ["std", "safe-encode", "safe-decode", "frame", "checked-decode"] }
indexmap = { version = "=2.15.0", features = ["serde"] }
rustc-hash = "=2.1.5"
libm = "=0.2.16"
ts-rs = { version = "=12.0.1", features = ["serde-compat"] }
schemars = "=1.2.3"
sha2 = "=0.11.3"
thiserror = "=2.0.24"
unicode-normalization = "=0.1.26"
smallvec = "=1.16.7"
# Legacy Godot binary save decoders (ruzstd / flate2) EXCLUDED — LOCKED (2026-12-23):
# one-shot JSON export script in frozen Godot only; NO in-app TTDB/TKV2 decoder in v2 (§2.6).
# Feature-gated / leaf-only:
rayon = "=1.12.0"                       # sim-combat/parallel only (off by default)
wasm-bindgen = "=0.2.130"               # edge/sim-wasm only (CLI must match)
clap = { version = "=4.6.10", features = ["derive"] }
napi = { version = "=3.18.0", default-features = false, features = ["napi8"] }
napi-derive = "=3.9.0"
napi-build = "=2.8.0"
steamworks = "=0.13.1"                  # edge/napi-steam only
proptest = "=1.12.0"                    # dev-deps only

[workspace.lints.rust]
unsafe_code = "forbid"
unused_must_use = "deny"

[workspace.lints.clippy]
unwrap_used = "deny"
expect_used = "deny"
panic = "deny"
disallowed_types = "deny"
disallowed_methods = "deny"
disallowed_macros = "deny"
iter_over_hash_type = "deny"

[profile.dev]
opt-level = 1
debug = "line-tables-only"
[profile.dev.package."*"]
opt-level = 3

[profile.release]
lto = "thin"
codegen-units = 1
panic = "unwind"
[profile.release-node]
inherits = "release"
panic = "unwind"                        # required for catch_unwind across N-API & Steam callbacks
strip = "symbols"
[profile.release-wasm]
inherits = "release"
opt-level = "s"
panic = "abort"                         # Worker restarts cleanly from last checkpoint
```

**Standalone `[lints]` on Edge Leaves:** All 9 library crates set `[lints] workspace = true` (enforcing `#![forbid(unsafe_code)]`, `wasm32-unknown-unknown` verified via `cargo check -p sim-wasm --target wasm32-unknown-unknown`). Because `forbid` cannot be relaxed locally (`E0453`), `edge/napi-sim`, `edge/napi-steam`, and `edge/sim-wasm` omit `lints.workspace = true` and define standalone `[lints]` blocks (`unsafe_code = "deny"` with per-block `#[allow]` + `SAFETY:` comments).

### 1.3 Toolchain, `clippy.toml` & Repo Guards

```toml
# v2/rust-toolchain.toml (rustc 1.100.1 verified locally; MSRV = 1.95)
[toolchain]
channel = "1.100.1"
components = ["clippy", "rustfmt"]
targets = ["wasm32-unknown-unknown", "x86_64-pc-windows-msvc"]

# v2/.cargo/config.toml (NO hardcoded rustc-wrapper or build.jobs!)
[target.x86_64-pc-windows-msvc]
linker = "rust-lld"
rustflags = ["-C", "target-feature=+crt-static"]
[target.x86_64-unknown-linux-gnu]
rustflags = ["-C", "link-arg=-Wl,-rpath,$ORIGIN"]
[env]
TS_RS_EXPORT_DIR = { value = "packages/bridge-types/src/generated", relative = true }
TS_RS_LARGE_INT = "number"              # bare u64/i64 banned in sim-api anyway (§3.1)
```

- **Build pool env vars (never in `.cargo/config.toml`):** Set `RUSTC_WRAPPER=sccache`, `CARGO_INCREMENTAL=0`, `CARGO_BUILD_JOBS=2`, and `CARGO_TARGET_DIR=v2/.targets/slot-{0..5}` per pooled Rust worktree slot. Solo interactive runs omit `sccache` for incremental speed.
- **Linux CI build:** Target `glibc 2.17` (`--use-napi-cross` / `cargo-zigbuild`), verify `$ORIGIN` rpath via `ldd` from Wave 1.
- **`v2/clippy.toml`:** `allow-unwrap-in-tests = true`, `allow-expect-in-tests = true`, `allow-panic-in-tests = true`; ban `std::collections::{HashMap, HashSet}` (use `OrdMap`, or `FxHashMap` for lookup-only — `iter_over_hash_type = "deny"` catches unordered iteration), `std::time::{Instant, SystemTime}`, `std::cell::RefCell`, platform math (`f64`/`f32` `powf powi exp exp2 ln log2 log10 sin cos tan atan2 tanh mul_add` → `sim_core::gmath`), `slice::sort_unstable*` → `gsort::*`, `IndexMap::{swap_remove, remove}` → `shift_remove`, `std::fs::*`, `std::env::*`, `std::thread::spawn`, `println!`, `dbg!`.
- **`deny.toml` (`exclude-dev = true`):** Ban `zstd*`, `openssl*`, `getrandom`, `rand`, `tsify*`, `tokio`, `chrono`, and `cc` except under `edge/napi-*`.
- **Repo guards:** Commit empty `v2/.gdignore` first. Append to `.gitattributes`: `v2/** text eol=lf`, followed by one binary line each (`-text`) for `png webp jpg ogg wasm node bin ttdb sav gz woff2`.

### 1.4 JS Workspace & Directory Layout

```yaml
# v2/pnpm-workspace.yaml
packages: ["apps/*", "packages/*"]
savePrefix: ""
onlyBuiltDependencies: ["electron", "esbuild"]
catalog:
  typescript: "6.0.3"
  react: "19.3.1"
  vite: "8.4.5"
  vitest: "5.1.2"
  three: "0.188.0"
  "@types/three": "0.188.0"
  electron: "45.8.2"
  electron-builder: "26.18.0"
  "@napi-rs/cli": "3.13.0"
  "@playwright/test": "1.66.1"
  zustand: "5.1.1"
  "@tanstack/react-virtual": "3.15.4"
  eslint: "10.17.0"
```

```text
v2/
├── .gdignore  AGENTS.md  Cargo.toml  Cargo.lock  clippy.toml  deny.toml  rust-toolchain.toml
├── .cargo/config.toml  pnpm-workspace.yaml  code-map.json
├── crates/{sim-core,sim-data,sim-rules,sim-combat,sim-state,sim-world,sim-story,sim-api,sim-session}/
├── edge/{sim-wasm,napi-sim,napi-steam,sim-cli}/   tests/sim-oracle-tests/ (LOCKED)
├── packages/{bridge-types,game-client}/
├── apps/{desktop,web}/   parity/{inventories,quirks,oracle_deviations.json,oracle.lock.json,coverage_summary.json}/
└── schemas/  benchmarks/  tools/{v2_check.py,oracle_diff.py,extractors/}
```

---

## 2. Simulation Core, Data Model & Persistence

### 2.1 Determinism Contract (`sim-core`)

v2-native and v2-wasm are **bit-identical** always. Against Godot: discrete outcomes & RNG state match exactly; `f64` formulas match within `<= 1e-9` relative (MinGW `pow`/`exp`/`log` vs `libm`, 164 call sites; last-bit discrete flips require printed margin `< 1e-12`).

- **IDs (NO `Ord` Derived):** `PersonId(NonZeroU32)`, `SectId`, `ProvinceId`, `RegionId`, `PlaceId`, `ItemId`, `EventId`, `TieId`, `AuctionId` derive `Clone, Copy, PartialEq, Eq, Hash` only. Implement explicit **`cmp_numeric`** and **`cmp_lex`** (`"p10" < "p2"` vs numeric `_id_key`). `Display`/`FromStr` emit canonical `"p123"` strings directly.
- **`Pcg32` (`sim-core::rng`):** Godot-exact port of `pcg32.hpp` with fixed `(DEFAULT_INC << 1) | 1`, `f32` `randf` (two draws + zero early-out), bounded-rejection `randi_range`, `randf_range`, `randfn` (locked against 10k-draw golden vectors + post-call `state`). ADR-0002: single session stream (`seed`/`state` serialized as decimal strings) + 32-bit FNV-1a keyed streams (`parity/rng_keys.json`).
- **`gmath` (`libm`):** `pow`, `exp`, `ln`, `sin`, `cos`, `tan`, `atan2`, `tanh`, `to_int` (truncation), `roundf` (half-away-from-zero), `posmod`, `snappedf`. CI hashes 1M evaluations across native and `wasm32`.
- **`gsort`:** `by_total(v, cmp)` runs stable sort and debug-asserts no adjacent ties. Use `godot_introsort` **only** where golden vectors prove ties occur; otherwise add explicit ID tie-break and record it.
- **`Breakdown`:** Carries `label_key`, `total`, and `steps` (l10n keys, never prose); derives `ts_rs::TS`.
- **`TextNorm`:** NFC normalization, Vietnamese diacritic fold (`đ`/`Đ` + stacked tones), 22 DOS reserved stems, FNV-1a safe slot stem.

### 2.2 Data Model: Keep vs. Cut (`sim-data`, `sim-state`)

- **KEEP:**
  - Dense monotonic **`Table<Id, T>`** (`rows: Vec<Option<T>>` with tombstones, `keys: Vec<Id>`, `slot_of: Vec<u32>`, `live: u32`, `next_id: u32`). O(1) get/insert/remove, exact insertion-order iteration (replace-in-place, erase+re-insert appends), compact preserving order only in S11 & pre-save.
  - Explicit **`living: Vec<PersonId>`** order matching `world_db.gd:2872`.
  - **`OrdMap<K, V>`** (`IndexMap` wrapper exposing `shift_remove` only) for derived-key maps (`standing`, `flags`). Lookup-only maps use `FxHashMap` (protected by `iter_over_hash_type = "deny"`).
  - Plain persisted record structs generated from Wave 0b `state_census.json` inside `sim-data::records`.
  - **6 private eager indices only** (`items.by_owner`, `items.by_named`, `ties.by_person`, `ties.pair`, `people.living`, `people.by_clan`). Indexed fields are private with setters; **`WorldDb::audit()`** rebuilds all indices and verifies equality after each season in tests/soaks.
  - Destructure `let WorldDb { people, sects, ledger, .. } = db;` into step-specific `Parts<'a>`. Use typed **`XPlan`** structs only for pure crate outputs (`CraftPlan`, `AllocPlan`) and parallel batch results.
- **CUT:** `slotmap`, hot/cold `PeopleTable`, custom `LookupMap`, `IdBiMap`, table `version` counter, universal `MutationBatch`, move-only linear `Escrow` token, `sim-model` crate.

### 2.3 `MoneyLedger` (`sim-state::ledger`)

- **Balances live ONLY in `MoneyLedger`** (`Vec<f64>` per holder ID). `Person` has no `linh_thach` field, so an unbooked purse write **cannot compile**.
- `Holder::{Sect(SectId), Npc(PersonId), Pool(MarketKey), Stash(MarketKey), Player}`; `transfer`/`mint`/`burn` take typed `Cause` enum; player transfers floor to whole stones; summation order equals table order (`gap = ΔM − (minted − burned − player_net)`, `|gap| < 1e-5`, `M` excludes player).
- **Listing-fee escrow (simple map beside `M`):** `hold_fee(lot, payer, whole)` / `release_fee(lot)` for player `reserved_listing_fee` (2% appraisal), invariant `Σ held = Σ deposited − Σ released`. Release immediately **after** lot *i* bidding closes and **before** its sold/unsold transfer (never bulk at auction start). Capture the `refund_person_deposit` non-player detach edge case as a vector before freezing behavior.
- All death, possession, detach, and heir transitions call **`migrate_player(from, to)`** (closes the −231.91-stone leak class, `64b8fa496`).

### 2.4 Pure Domain Crates (`sim-rules`, `sim-combat`)

- **`sim-rules`:**
  - `character/`, `items/`, `crafting/` return typed plans (`CraftPlan`) and order-independent `Breakdown`s.
  - `dao/`: CSR graphs built once into `Arc<GameData>`, asserting **8,066 / 8,933 / 70** (Dao Do v5) and **44,599 / 60,251 / 301** (Ways) + `map_sha256`. Fixed bitset (1,009 B for Dao Do) + purchase-order `Vec<NodeIx>`. Persist node **string IDs**, never `NodeIx`.
  - `interaction_rules/`: pure formulas split out from verbs.
  - `text/`: headless `ProseComposer` + Tier-2 overlay loader + chronicle/quest/biography rendering.
- **`sim-combat`:** Ported from `native/fight_core/src/*.hpp` (NOT GDScript). Single monomorphised solver `fight<R: Rolls, L: TraceSink>(a, b, opts, rng, sink) -> Outcome` shared by ranking (`NoTrace`), playback (`Rows`), and oracle (`Trace`). Exhaustive `match` over flat `Vec<Op>`; 633 `not_run` effects compile to explicit `Inert(reason)`. Optional `parallel` feature (`rayon`) maps `(season_seed, a_id, b_id)` into indexed slots and folds sequentially in pair-ID order → **byte-identical** for 1, 2, or 16 threads.

### 2.5 Season Pipeline & `WorldTicker` (`sim-session`)

`pass_season(mode: Mode)` wraps `WorldTicker` (`game_session.gd:1548-1866`). Observer mode uses a **separate** `_pass_world_only_season` path (never calls `_yearly()` or player hooks).

1. **Pre-tick (Mortal only):** techniques → rent → cultivation → upkeep → natal/exhaustion checks.
2. **S0 (both modes):** auto-resolve open periodic auctions → **`season += 1`** → expire flags → yearly/season-start hooks (Mortal) → **apply `T−1` ratings batch**.
3. **`WorldTicker` (`const ORDER: [Step; N]`, explicit `TickCtx` replacing leaked locals):**
   `S1 → S2_spring → S2_people → S3_sects → S4_admission → S4b_beasts → S5_duels → S6_map_prod → S6_provinces → S6_abode → S6_beasts → S6_map_change → S7_economy → S7a_money → S7b_auctions → S8_claims_prepass → S8_interaction → S8_event_engine → S8_scripted → S8_cast_life → S8_living_era → S8_evergreen → S8_marriages → S8_3_agency → S8_natal_sync → S8b_ties → S9_traits → S10_news → S10b_dynamic_ages → S11_prune`
   - `S9_traits` and `S10_news` are empty markers today (keep names, write no code).
   - `S8_3_agency` takes **no `session.rng`** (ADR-0017); `scripted`/`cast_life`/`event_engine` do, in exact call order.
   - `S11_prune` is staggered: spring (dead/events), summer (items/expired event state), autumn (living-NPC clutter), winter (dead cast/auctions).
4. **Post-tick:** reconcile player sect/widow/refunds → companions → quests → `StatSheet` rebuild → old-age check → **`_start_ratings()`** (stored for `T+1`; live budget `2,400`, stress `6,000` reported separately).

### 2.6 Data Loading (`sim-data`) & `TTD2` Persistence (`sim-session::save`)

- **Data Loader:** `trait AssetSource` (`base_dir` + optional `override_dir`, whole-file replace). Loads 88 active JSONs + `_shard_manifest.json` (`_meta.json`, ordered `shards[]`, `scalar`/`concat_list(unique_key)`/`merge_dict`). Monolith + shard folder co-existing = error; duplicate JSON keys rejected via custom visitor; ignore `l10n/` and `archive/`. Drop raw `serde_json::Value` after typing (headless RSS `<= 300 MiB`). `DefId<T>` implements **neither** `Serialize` nor `Deserialize`.
- **`TTD2` Format (Single Byte Format on Desktop, Web & Cloud — LZ4 Everywhere):**

```text
"TTD2" | u16 format | u32 meta_len | u32 raw_len | [u8; 32] sha256(compressed body) | uncompressed meta JSON (slot card — no sidecar!) | lz4_flex(rmp-serde named maps)
```

- Measured on real Y1400 save (16.38 MB raw): `lz4_flex` frame = **8.06 MB, 28 ms encode / 16 ms decode** (pure Rust, wasm32-safe). Save-local `Vec<String>` table encodes all `DefId<T>`.
- **OOM & Depth Safety (No Custom `BoundedDeserializer`):** Cap file size `<= 64 MiB`, verify SHA-256 on compressed bytes **before** decompressing, `Read::take(raw_len + 1)` capped at `256 MiB`, and set `rmp-serde` 1.3.1 **`set_max_depth(128)`** (relying on `indexmap` 2.15 cautious preallocation), verified by Wave 0a Spike S4 fuzzing. Switch large tables to positional `{fields, rows}` **only** if S4 real Y200 save load exceeds `100 ms`.
- **`FrontendBlock` (ADR-0007):** 9 top-level keys (`outliner_pins`, `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`, `observer_last_run_speed`, `observer_auto_pause`, `observer_drawer_open`, `map_traveler_filter`, `observer_map_lens` + legacy `map_lens` alias) and 19 `observer_auto_pause` sub-keys (`preset`, `spoiler_safe_duels`, 17 triggers; `story` preset defaults; transient `has_pins` never saved). Per-field fallback decode so corrupt UI prefs never fail sim load. Continue-mode clears only `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`.
- **Sim never touches disk:** returns bytes; host writes `tmp → fsync → rename` + `.bak` (desktop) or OPFS (Worker).
- **Legacy Godot Saves — LOCKED (2026-12-23):** One-shot JSON export script in frozen Godot — **NO in-app binary `TTDB`/`TKV2` decoder (`ruzstd`/`flate2`) inside `v2`.** Wave 1 reads **full-precision JSON only** (`serde_json/float_roundtrip`) for oracle pre-states and migration imports.

---

## 3. Bridge, Electron `utilityProcess`, WASM & Steam

### 3.1 `ts-rs` v12 Wire Contract (`sim-api`)

- **Sole DTO source:** `ts-rs` v12 unconditional derives → `packages/bridge-types/src/generated/` (CI checks `git diff --exit-code`). Zero `tsify`, zero `serde-wasm-bindgen`.
- **Wire rules:** UTF-8 JSON bytes on both Desktop and WASM (`JSON.parse`). Enums tagged `#[serde(tag = "kind", rename_all = "snake_case")]` with struct/unit variants only (no tuple/`flatten`/untagged). `Option<T>` always `T | null`. **Ban bare `u64`/`i64`** (seeds, hashes, `rng_state` use string newtype `U64Str`). No `serde_json::Value` escape hatches; `Command` uses strictly typed variants.
- **On-demand columnar JSON (NO 60 Hz stream):** Game is turn-based (`fight_playback.gd` replays recorded rows). Send fight trace once, map snapshot once/season, Dao Do static asset as columnar JSON. **Cut `bytemuck` / `FRAME_LAYOUT` / `SharedArrayBuffer` from Wave 1** — reinstate binary payloads only if Spike S2 measures `> 4 ms` parse on a real trace. Note: `MessagePortMain` **copies** buffers (transfer list accepts ports only, not `ArrayBuffer`s).
- **Views, not 276 queries:** ~23 screen `ViewReq`s + ~25 `Preview`s; `parity/query_map.json` maps 100% of the 276 Godot queries to a DTO field or `dropped:<reason>`.
- **Legacy Godot Saves — LOCKED (2026-12-23):** One-shot JSON export script in frozen Godot — **NO in-app binary `TTDB`/`TKV2` decoder (`ruzstd`/`flate2`) inside `v2`.** (See §2.6.)

### 3.2 Desktop Process Model & WASM Parity

```text
main process (apps/desktop)                 utilityProcess "sim" (sim-process.js, ~40 LOC)     renderer (sandbox, contextIsolation)
  napi-steam (steamworks =0.13.1)             napi-sim (synchronous JS event loop!)               React + Three (WebGLRenderer)
  pre-whenReady init, 33 ms pump              NO inner Rust std::thread / mpsc / TSFN!            GameClient(MessagePort)
  brokers MessageChannelMain ONCE  ─────────► post(bytes) -> bytes | step() -> bytes  ◄────────►  UTF-8 JSON bytes
```

- **Identical loop on Desktop and WASM:** `sim-process.js` (~40 LOC) and the WASM Web Worker both call `SimHost::{post(bytes) -> bytes, step() -> bytes}` synchronously — 1 season per `step()`, yielding on their own JS event loop between steps so cancel lands in `<= 10–20 ms`. Every call is wrapped in `catch_unwind` (on panic: mark poisoned, emit `SimFault`, reload last autosave; main restarts a crashed `utilityProcess` once).
- **Fallback:** Move `napi-sim` to main behind `GameClient` **only** if S2 fails or tree RSS exceeds `1,400 MiB`.
- **Banned (CI):** `ipcRenderer.sendSync`, `Buffer::from_external`, `remote`, `nodeIntegration: true`, `SharedArrayBuffer` (no COOP/COEP needed anywhere).

### 3.3 Steam & Packaging (`apps/desktop`)

- **Startup order:** `restart_app_if_necessary(APP_ID)` (exit if true) → `Client::init_app` (fallback `NullSteam`) → switches → single-instance lock → `app.whenReady()`.
- **Main actor:** `setInterval(run_callbacks, 33)`, every `extern "C"` callback inside `catch_unwind` (3 panics disable Steam for session); `drop(client)` on `before-quit`.
- **Packaging:** `electron-builder` `dir` target; frozen `productName` + `appId`; `app.asar` holds JS only (fuses: `runAsNode` off, `onlyLoadAppFromAsar` on); unpack `.node`, `.dll`, `.so`, and `assets/**` (`extraResources`, excluding superseded portraits from `export_presets.cfg`). **No `steam_appid.txt`**, **no `electron-updater`**.
- **Cloud & flags:** Steam Auto-Cloud on `userData/saves/` only (verify hash before exit to prevent blank Proton uploads); `disable-renderer-backgrounding` + `backgroundThrottling: false`; `--in-process-gpu` **opt-in only** (never default); Steam Input in Rust (~14 named actions, no `navigator.getGamepads`); `app://` custom protocol serves assets with **HTTP Range** support (required for streamed music). CSP: `script-src 'self' 'wasm-unsafe-eval'`.

---

## 4. Frontend, Three.js (`WebGLRenderer`), VFX, Audio & IME

### 4.1 Renderer: `WebGLRenderer` + GLSL (`three@0.188.0`) from Day 1

- **Single persistent `<canvas>` + `WebGLRenderer` for app life** (re-parented across views; zero context-recreation leaks). **NO `WebGPURenderer`, NO TSL, NO fake fallback abstraction.**
- Port the 20 existing `.gdshader` files (17 fight) cleanly to GLSL. On-demand rendering for Map and Dao Do (0 idle frames).
- **~40-line `ResourceScope`:** All geometries, materials, textures, targets, listeners registered via `scope.own(x)` and disposed in reverse order on unmount. ESLint bans bare `new THREE.*` outside `render/core`. Gate: 30 mount/unmount cycles with `Δgeometries = Δtextures = 0` in Playwright. (Cut `FinalizationRegistry`.)
- **Map:** Tiled painted paper/relief LRU, province ID texture + 705-entry palette (lens switch uploads 3 KB), instanced travellers/borders, `<= 150` pooled DOM labels, CPU ID-grid picking.
- **Dao Do / Way:** Single `InstancedMesh` (8,066 nodes) + instanced edge ribbons (8,933 edges) + data-texture state + CPU grid-hash picking + DOM labels (`<= 60` visible notables). Reused for 301-Way.

### 4.2 Fight & VFX (`P4a` / `P4b`): 28 Archetypes + 1 Beat Interpreter

- **P4a (Migration Gate):** Portrait-frame fighters behind a 4-method `FighterVisual` slot:
  ```ts
  export interface FighterVisual {
    load(art: FighterLook, scope: ResourceScope): Promise<void>;
    pose(p: Pose, t01: number): void;
    anchor(a: "head" | "hand" | "chest" | "feet"): Vec2;
    dispose(): void;
  }
  ```
- **VFX:** `vfx_recipes.json` drives **28 archetypes + 1 pure `setTime(tMs)` beat interpreter** (+ mandala GLSL shader + pooled sprites/flipbooks; scrub-exact at `1×`/`2×`/`4×`), covering 668 arts, 57 wards, 27 talismans, 23 bosses. Wave 0b audits what sits outside `vfx_recipes.json` in `fight_vfx_layer.gd`. Single flash limiter: **`<= 3 flash/s`**, disabled under `reduced_motion`.
- **P4b (Post-Cutover):** Living painted fighters (Style C default, Chibi option; 5,420-image batch, D1–D8) drop into `FighterVisual` with zero timeline/VFX edits.

### 4.3 Streaming Web Audio (5-Bus Full Parity)

- **Stream music & ambience via `<audio>` → `MediaElementAudioSourceNode`** over `app://` with HTTP Range support (eliminates 1+ GB decoded `AudioBuffer` RAM bomb!). Short **SFX-only** `AudioBuffer` LRU capped at **`<= 48 MB`**.
- Graph: separate `voice → bus → duck → Master → limiter` gain nodes (`default_bus_layout.tres` thresholds); 9 music pools + 5 ambience pools (`audio_config.json`, 2.2 s / 0.9 s fades, 4–12 s silence gaps, repeat memory 5); voice caps `8` SFX / `4` UI / `6` combat / `2+2` A/B decks; click-free `cancelAndHoldAtTime` → `setTargetAtTime`/`linearRampToValueAtTime`; autoplay unlock on first gesture.
- **`CombatSfxMixer`:** 4-layer stems, 40–60 ms cooldowns, ±3% pitch jitter, tier-3 duck (−9 dB / −2 dB fast), seek/pause mute within `30 ms`. **`MusicPlayerWidget`** at parity.

### 4.4 UI Shell, Auto-Routes, L10n & Unikey/EVKey IME

- **`import.meta.glob` auto-routes** (`apps/web/src/routes/*.route.tsx`, lazy components, duplicate kind/hotkey throws at boot). **All 42 `src/ui/windows/*.gd` files classified (23 routed kinds incl. `dao_do` matching `read_window`):**
  - **16 side panels (`WindowHost`):** `character`, `inventory`, `relationships`, `rankings`, `sect`, `province` (`provinces`), `wiki`, `codex`, `quests`, `news`, `beasts`, `market`, `barter`, `economy`, `character_finder`, `world_legends`.
  - **6 full screens (`FullScreenHost`, + `dao_do` from `src/ui/dao_do/` = 7):** `abode_screen`, `tribulation_screen`, `succession_screen`, `refining_window`, `talisman_screen` (`talismans`), `auction_house` (`auction`).
  - **8 overlays:** `centre_window` (Z7), `god_mode_drawer`, `observer_journal_window`, `perk_picker_overlay`, `places_panel`, `map_context_menu`, `game_menu`, `companion_material_picker`.
  - **6 `ui/components/` + 6 host/helper:** `item_card_view`, `focus_comparison`, `build_preflight_strip`, `illustrated`, `place_land_plate`, `text_panel` | `window_host`, `full_screen_host`, `game_window`, `window_ui_helpers`, `wiki_data` (query), `non_combat_vfx_fx` (`render/fx`).
- **Pure shell reducers (zero DOM):**
  - **`EscRouter`:** `pickEsc(s)` (14 outcomes, `tooltip_first` branch) proven against the full **40,960-row truth table** (13 booleans × 5 focus values).
  - **`WindowHost`:** 20-entry history (`ui_windows.json`), `isBusy` cache, scroll restore, forward-drop on open-after-back.
  - **`FullScreenHost`:** `F1` Wiki suspend/resume + armed-confirm cancel.
  - **`TooltipChain` (ADR-0005):** depth 5 then wiki, lockable, outside-click swallow, portal `popover="manual"`, renders `Breakdown` tables, keyboard `aria-describedby`.
- **State & CSS:** Tiny `useView` cache (`useSyncExternalStore` keyed `(req, locale, epoch)`, no React Query); Zustand for `FrontendBlock`/shell only; `[data-theme="rosewood"]` CSS custom properties (no raw hex); `@tanstack/react-virtual` for >100 rows; ESLint bans `three` in `ui/` and `react` in `render/`.
- **L10n:** Tier-1 `.po` in TS (`en`/`vi` strict 0 `[MISSING:` & 0 raw `{token}`, 8,574 keys; `zh_CN` Beta fallback safety + CJK fonts + `<=` baseline missing; `en_PSEUDO` overflow test). Tier-2 overlays + prose in Rust `sim-rules::text` (views return localized data for `Request.locale`).
- **Vietnamese IME (Unikey / EVKey send synthetic Backspace + Unicode `WM_CHAR`):** (1) **Uncontrolled text inputs** (`defaultValue` + ref; never overwrite `value` while focused), (2) NFC on commit only (120 ms debounced copy for filtering), (3) ignore global hotkeys when editable focused (except Esc / Ctrl+Alt) and when `isComposing || keyCode === 229`, (4) no `maxLength` attribute (enforce on commit), (5) **manual Windows Unikey + EVKey test in Wave 1/2** (not Wave 5!).

---

## 5. Lean Test-First Oracle, Mutation Gate & Agent Ops

### 5.1 Pre-Tag Checklist — APPROVED by user (2026-12-23)

> **Status: APPROVED by user (2026-12-23).** Approved rebuilding `fight_core_py.dll`, adding the proven-inert `step_hook`, and fixing the 623-node Way 100× scale bug in data via explicit per-record rule-text list. Audit items 2–4 remain at frozen-Godot parity.

1. Rebuild stale Dec 22 **`fight_core_py.dll`**.
2. Add proven-inert, null-by-default `step_hook` in `WorldTicker` (prove `sim_projection_hash` + `rng_state` identical with/without hook across seeds 11/23/37 × 40 seasons, ratings off/on).
3. Fix the 623-node Way 100× scale bug **in data** via explicit per-record rule-text list (NOT a `|v| > 1` heuristic; reconcile 401/156, 623/189, 404 counts), keeping audit items 2–4 at parity (or signed `oracle_deviations.json` entries — user signs only).
4. Check out pinned `../my-game-oracle` git worktree (`setup_worktree.py` copies untracked DLLs + isolates `user://`, run with `TTD_DISABLE_DATA_CACHE=1`), lock commit/DLL/`assets/data` SHA-256 in `parity/oracle.lock.json`.

### 5.2 Five Lean Oracle Layers (Zero Mocks, Direct JSON Loading)

1. **Primitives (blocks Wave 1):** Godot `Pcg32` (10k draws + `state`), `gsort` tie vectors, `libm`/`gmath`, `TextNorm`, number formatting.
2. **Combat Exact Oracle:** `fight_core_py.dll` (`fc_run_batch` + `fc_probe_*`) driven via Python JSONL for **unlimited exact fight fuzzing** + `native/sim_cli` / 62 parity fixtures + 70 Dao Do + 379 trigger-action pairs + 633 `not_run` for `build_compiler` parity (exact match; **no Wilson/KS combat tier**).
3. **Season Chains (Per-Step RNG + Delta):** Anchor at season start (handling Godot's 570 `static var`s safely), run forward across **2 seeds × 8–12 seasons**, compare `rng_state` + delta after each step (jump into step *k* only for lane isolation).
4. **Auto-Scanned Action Vectors:** All **164** router actions + **7** turn verbs + **25** god ops + direct `session.run` (1 success + 1 refusal each, sharing 8–12 JSON pre-states, deltas only) + **0 unconsumed save paths** check (139 person fields, 73 item fields).
5. **35-Check Soak Envelope:** Extracted `pass_*` keys from `rebench_w10_clean_800s.json` / cycle-15 reports + **fresh-seed holdout** at Gates 2, 3, 4 (OS random seed logged).

**Oracle discipline:** `oracle_diff.py` exit codes `0` match, `1` diff, `2` stale hash, `3` harness error (`2`/`3` never pass). **No mocks** — Wave 1's JSON importer loads real imported Y200 state straight into `sim-session` for Wave 2 UI views.

### 5.3 Mutation Gate (12 Real Commit-Referenced Bugs + 5 Rust Mutants)

At **Gate 0.5**, re-inject 12 real fixed bugs (1 per subsystem) in a scratch Godot worktree — 12/12 must turn the oracle red:

| # | Subsystem | Real Bug (Commit) | Must Fail |
|---:|---|---|---|
| 1 | Ledger | Heir promotion bypasses ledger, −231.91 stones (`64b8fa496`) | Action `succeed_heir` gap |
| 2 | Crafting | Refining kiln-fee pre-check dropped (`64b8fa496`) | Action refusal vector |
| 3 | Combat | Status timer/debuff not cleared (`3e76398cc`) | Layer 2 exact trace |
| 4 | Events | Follow-up fires for dead NPC (`64b8fa496`) | Step `S8` |
| 5 | Auctions | Settle skips reserve-floor re-check (`64b8fa496`) | Step `S7` |
| 6 | Sects | Conquest drops loyalist drift (`64b8fa496`) | Step `S3` |
| 7 | Build Gen | `art_tag_grant`/`root_lacks` preflight mismatch (`64b8fa496`) | View `build_preflight` |
| 8 | Relationships | Sworn siblings kill each other in arc duels (`1fc51d585`) | Step `S8` / soak |
| 9 | Ties / S11 | Betrayal leaves spouse intact / wrong-season prune (`5e225e476`) | Step `S8b` / `S11` |
| 10 | Save/Reload | NPC pools stale after `is_player` flip (`0f41feec5`) | Save-reload-continue |
| 11 | God Mode | Divine checkpoint cache survives rollback (`7923300e9`) | `god_mode_op` vector |
| 12 | L10n | Raw Vietnamese leaked in English text (`471567bfe`) | View text dump |

At **Gate 4**, the auditor injects **5 unknown Rust mutants** (chosen independently of implementers); all 5 must fail CI.

### 5.4 Cut Bloat, `v2_check.py` & Agent Operations

- **Replace 12 × 250-line prose contracts** with auto-generated inventories (`state_census.json`, `actions.json`, `query_map.json`, `rng_keys.json`, `sort_sites.json`, 471-suite `coverage_summary.json`) + `<= 80`-line domain quirk notes.
- **`v2_check.py`:** Fast inner loop (`< 15 s` warm: touched-crate `cargo check/clippy/nextest`, `tsc --noEmit`, eslint on changed files, LOC, locks, DAG test) vs. `--ci` (`--workspace`, `cargo check -p sim-wasm --target wasm32-unknown-unknown`, `ts-rs` + schema diff, `cargo deny`, 88-JSON roundtrip, static bans, 471-suite manifest, Playwright smoke).
- **LOC caps:** `<= 800` soft / `<= 1,200` hard excl. `#[cfg(test)]` (`1,500` waiver for pure DTO/match/CSS tables).
- **Locks & tooling:** Pre-commit/CI lock on `tests/sim-oracle-tests/**`, `tools/oracle*`, `parity/{oracle.lock,oracle_deviations}*`, `Cargo.toml` lints, `clippy.toml`, crate manifests, eslint configs. Use `python -I tools/qa/gd_index.py` for legacy files `> 1,500` LOC. Single-writer barriers: `Cargo.toml`/`.lock`, `pnpm-lock.yaml`, `sim-api`, `sim-data::records`, `parity/` sign-offs.

---

## 6. Wave 0–5 Execution Map

| Wave | Scope & Parallel Lanes | Hard Exit Gate |
|---|---|---|
| **0a** | Pre-tag checklist (§5.1); `v2/.gdignore`, `.gitattributes`, workspace scaffold, `v2_check.py`; **4 spikes:** **S1** Steam (`napi-steam` pre-ready, 33 ms pump, forced callback panic survives, overlay check, `NullSteam`), **S2** `utilityProcess` + `MessageChannelMain` (10k × 64 KB round trips, `p99 <= 4 ms`, cancel `<= 20 ms`, crash restarts once, check JSON trace parse `<= 4 ms`), **S3** `WebGLRenderer` persistent canvas + `ResourceScope` (30 cycles 8k-instance scene, `Δgeom = Δtex = 0` under SwiftShader), **S4** `ts-rs` + JSON native/wasm hash parity + real Y200 `TTD2` `lz4_flex` roundtrip + 5 malformed/bomb/depth-128 fuzz inputs return `Err` | S1–S4 PASS; `v2_check.py --ci` green; Y200 load `<= 100 ms` (else enable `{fields, rows}`); JSON trace parse `<= 4 ms` (else reinstate binary payload) |
| **0b** | Auto-generated inventories (`state_census.json`, `actions.json` 164+7+25, `query_map.json`, `rng_keys.json`, `sort_sites.json`, 471-suite `coverage_summary.json`, `esc_truth.json` 40,960 rows, `vfx_recipes` gap audit) + `<= 80`-line quirk notes; **12-bug Gate 0.5 mutation test** | 12/12 mutants red; oracle self-diff clean; locks active; Blind Opus Gate 0 PASS |
| **1 Spine** | `sim-core`, `sim-data` (88 JSONs + shards + census structs + `schemars`), `sim-state` (`WorldDb` + `MoneyLedger`), `sim-api`, minimal `sim-session` (`SimHost` + full-precision JSON loader + `TTD2`), `sim-wasm`, `napi-sim`, `sim-cli`, `apps/desktop` (`utilityProcess`), `apps/web` shell + auto-routes + `useView` | Layer 1 primitives exact; 88 JSONs lossless; real imported Y200 JSON loads in `sim-session`; 1 command + 1 view live in Electron & WASM; native = wasm hash; fast check `< 15 s` |
| **2 Rules** | `sim-rules` (`character`, `items`, `crafting`, `dao`, `interaction_rules`, `text`), `sim-combat` (`compile`, `fight`, `tribulation`, `ranking` + `parallel`); Map (`WebGLRenderer`), HUD, `EscRouter`, `TooltipChain`, L10n, streaming Audio | Layer 2 exact oracle + `fight_core_py.dll` fuzz PASS; 1/2/16T identical; Dao 8,066 / 44,599 hashes; `EscRouter` 40,960/40,960; **manual Windows Unikey/EVKey PASS**; Gate 2 holdout + audit |
| **3 World** | `sim-world` (all 11 folders, optional `sim-economy` split only if warm check > 10–15 s), `sim-story` (all 7 folders); Fight **P4a** (28-archetype VFX + `FighterVisual`), Dao Do / Way, windows batch 1 (10) | Layer 3 season chains (2 seeds × 8–12 seasons, `rng_state` + delta/step); `MoneyLedger` + listing-fee + `TieTick` proptests; **0 unconsumed save paths**; P4a 30-cycle `0` leak; Gate 3 holdout + audit |
| **4 Full Sim** | Full `sim-session` (`pass_season`, observer path, `worldgen`, 100% `query_map`, `god_mode`, `meta`, `TTD2`; JSON-only legacy import — no `TTDB`/`TKV2` decoder); remaining windows (all 42 files / 23 routed kinds), `napi-steam` Cloud/Input/Overlay, unpacked packaging, production WASM | **Zero mocks**; 164+7+25 actions PASS; 35-check 800-season soak (`|gap| < 1e-5`, ratings `2,400` live & `6,000` stress reported separately); Y200 save/load `<= 100 ms`; headless RSS `<= 300 MiB`; fuzz + 471/471 manifest; **5 Rust mutants red**; Gate 4 holdout + audit |
| **5 Cutover** | Full Playwright L6 matrix (23 kinds + overlays × `720p`/`1080p` × `en`/`vi` strict + `zh_CN` Beta, `0` leak, `<= 3 flash/s`, `reduced_motion`); real-GPU RSS `<= 1,400 MiB`; Steam + Deck + 3-browser WASM smoke; replace Python/C++ balance tools with `sim-cli`/WASM | User sign-off → tag `legacy-godot-4.7.1-final` → cutover (**P4b** ships post-cutover into `FighterVisual`) |

---

## 7. Performance Targets & Explicit Cut / Rejected Register

| Metric | Godot 4.7.1 Clean Baseline (`rebench_w10_clean_800s.json`) | v2 Target |
|---|---:|---:|
| `WorldTicker` mean / p99 | `181.49 ms` / `333.68 ms` | `<= 10 ms` / `<= 20 ms` (ratchet from W3) |
| 800-season soak (`off` / `compact` / `full @ 6,000`) | `—` / `—` / `322.08 s` | `<= 2.0 s` / `<= 5.0 s` / `<= 12–15 s` solo (`2,400` live reported separately) |
| Y200 save / load (`TTD2` `lz4_flex`) | `4.6 MiB` zstd / `1,217 ms` load | `<= 100 ms` / `<= 100 ms` (`~8 MiB`) |
| RSS: headless `sim-cli` / desktop tree (Y1400) | `—` / `1,637.93 MiB` | `<= 300 MiB` / `<= 1,400 MiB` |
| Fast test suite (`cargo nextest`) | `458.4 s` (471 GdUnit4) | `<= 15 s` |

| Explicitly Cut / Rejected | Replaced By |
|---|---|
| `slotmap`, hot/cold `PeopleTable`, `LookupMap`, `IdBiMap`, table `version`, universal `MutationBatch`, linear `Escrow` token | Dense `Table<Id, T>`, explicit `living`, `FxHashMap` + `iter_over_hash_type`, `OrdMap`, `hold_fee`/`release_fee` map, `XPlan` |
| `sim-model` crate, `dag.toml` ceremony, 12 × 250-line prose contracts | Records in `sim-data`, 1 `cargo metadata` unit test, auto-generated inventories + `<= 80`-line quirk notes |
| `zstd` in core, custom `BoundedDeserializer`, `bytemuck`/`FRAME_LAYOUT`/60 Hz stream, `SharedArrayBuffer` | `lz4_flex` + SHA-256 + `Read::take` + `set_max_depth(128)`, on-demand columnar JSON |
| Inner Rust `std::thread` / `mpsc` / `TSFN` inside `utilityProcess`; `lld-link`; `typescript 7.1.2` | Synchronous JS-loop `utilityProcess` (`sim-process.js`), `rust-lld`, `typescript = "6.0.3"` |
| `WebGPURenderer` / TSL / fallback abstraction, `FinalizationRegistry`, decoded-music `AudioBuffer` LRU, React Query | `WebGLRenderer` + GLSL, ~40-line `ResourceScope`, `<audio>` → `MediaElementAudioSourceNode` + 48 MB SFX LRU, `useView` |
| `ReplayClient` / mocks, Wilson/KS combat tier, 20-bug synthetic mutation list, `#29 narrative_llm`, `debug_terminal` | Direct Wave 1 JSON load, `fight_core_py.dll` exact fuzz, 12 real commit-referenced bugs, `sim-cli` |
