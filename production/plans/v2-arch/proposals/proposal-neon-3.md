# Ten Thousand Daos — v2 Complete Architecture Blueprint (Proposal Neon-3)

- **Author:** Independent Architect #3 (Neon XHigh)
- **Target Implementers:** `gemini-helium-xhigh` parallel lanes across Waves 0–5 (coordinated by 3 `neon-high` Domain Architects, audited by read-only `claude-opus-5-5` Blind Gate Audits)
- **Toolchain Baseline (Verified 2026-12-23):** `rustc 1.100.1`, `cargo 1.100.1`, `node v22.19.0`, `pnpm 10.34.10`
- **Frozen Reference Oracle:** Tagged Godot 4.7.1 + C++17 checkout `oracle-ref-v1` (read-only until Wave 5 cutover)
- **Core Thesis:** Eliminate Godot/C++ marshaling and GDScript shadow-SoA complexity (`world_db.gd` 9,332 LOC, `map_screen.gd` 25,228 LOC) through a **pure-Rust, zero-C-dep WASM-safe simulation core**, a **session-edge DTO contract crate** that prevents UI edits from rebuilding domain crates, a **unified async `GameClient`** across Electron (`napi-rs` + `MessagePort`) and WASM Worker, and **imperative Three.js + React/CSS HUD** verified by a **hash-locked, mutation-tested, fresh-seed oracle**.

---

## 1. Workspace, Build & Acyclic Rust Crate DAG

### 1.1 Challenge & Improvement to Baseline DAG

The baseline plan places `sim-api` (276 query DTOs + 107 commands) below all domain crates (`sim-character`, `sim-dao`, `sim-combat`, `sim-world`, `sim-events`) and places `sim-state` (`WorldDB`) below `sim-character`/`sim-dao`. That causes two structural defects:
1. **Rebuild Blast Radius:** Any UI field tweak in `sim-api` forces Cargo to recompile all 6 domain crates, destroying the `< 15 s` inner loop and turning `sim-api` into a serial choke point.
2. **Typed Record Inversion:** If `sim-state` cannot import `sim-character` (`LinhCan`, `CultivationState`, `TraitSet`, `ItemRecord`) or `sim-dao` (`DaoDoAlloc`, `WayAlloc`), `WorldDB` must either duplicate structs or regress to untyped `serde_json::Value`.

**Our Cleaner 14-Member Acyclic DAG (12 Prod Crates + `sim-oracle-tests` + Edge `desktop-napi`):**
- Move `SimError`, `Breakdown`, `RngStreamId`, `TextNorm`, and all typed IDs into **`sim-core`**.
- Reposition **`sim-api`** as a **session-edge contract crate** depending ONLY on `sim-core` and imported ONLY by `sim-session`, `sim-bridge`, `sim-cli`, `sim-oracle-tests`, and `desktop-napi`. Domain crates **never** depend on `sim-api`.
- Place **`sim-state`** (`WorldDB` + `MoneyLedger`) at Layer 4 **in parallel with `sim-combat`**, depending on `sim-character` + `sim-dao` so `WorldDB` stores 100% strongly-typed records with zero struct duplication.
- Keep `desktop-napi` in `[workspace].members` (for **one single `v2/Cargo.lock`**) but omit it from `default-members`; WASM CI checks `-p sim-bridge` (transitively verifying all 11 WASM-safe crates `sim-core..sim-bridge`).

```mermaid
flowchart TD
    CORE["L0: sim-core (IDs, LookupMap, Pcg32/RngStreamId, Breakdown, SimError, TextNorm, libm, SaveEnvelope)"]
    DATA["L1: sim-data (_shard_manifest, DefId<T>, Arc<GameData>, schemars v1)"]
    API["L1 (Edge): sim-api (107 Commands, 276 Query DTOs, FrontendBlock, AudioCue; opt ts-export)"]
    CHAR["L2: sim-character (pure: stats, linh_can, traits, beasts, cult, items, crafting)"]
    DAO["L3: sim-dao (pure: Dao Do v5 8,066n, 301-Way 44,599n, allocator plans)"]
    COMBAT["L4: sim-combat (pure: fight, tribulation, rankings; opt rayon 'parallel')"]
    STATE["L4: sim-state (WorldDB disjoint arenas + hot/cold SoA + MutationBatch, MoneyLedger, Escrow)"]
    WORLD["L5: sim-world (705 provinces, economy/auctions, sects, TieTick, build_gen, rating_bg_compile)"]
    EVENTS["L6: sim-events (342 stories / 1,112 events, quests, interaction/voice)"]
    SESSION["L7: sim-session (WorldTicker S0..S11_prune, S8.3 agency, GameSession, GameQuery, meta, persistence)"]
    BRIDGE["L8: sim-bridge (ts-rs v12 exporter, bytemuck FRAME_LAYOUT, wasm-bindgen JSON)"]
    CLI["L8 (Native): sim-cli (headless runner, oracle dumper, export-schemas, balance tools)"]
    ORACLE["L8 (Locked): sim-oracle-tests (3-tier combat, 107-action, 20-bug mutation, fuzz, soak)"]
    NAPI["L9 (Native Edge): desktop-napi (napi-rs v3 + steamworks-rs 0.13.1)"]

    DATA --> CORE
    API --> CORE
    CHAR --> DATA
    DAO --> CHAR
    COMBAT --> DAO
    STATE --> DAO
    WORLD --> STATE
    WORLD --> COMBAT
    EVENTS --> WORLD
    SESSION --> EVENTS
    SESSION --> API
    BRIDGE --> SESSION
    BRIDGE --> API
    CLI --> SESSION
    ORACLE --> SESSION
    NAPI --> BRIDGE
```

### 1.2 Root Workspace Manifest (`v2/Cargo.toml`) & WASM-Safe Pinned Crates

**Why zero C-linked crates in `sim-*`:** Linking `zstd` (`zstd-sys`) breaks `wasm32-unknown-unknown` without Emscripten/C-ABI hacks. Instead, default `TTV2` saves use pure-Rust `lz4_flex` (`frame` mode), legacy Godot `TTDB` v1/v2 Zstd saves decode everywhere via pure-Rust `ruzstd`, and legacy Godot gzip-JSON saves decode via pure-Rust `flate2` (`rust_backend` / `miniz_oxide`). `zstd` is strictly an optional native-only feature (`native-zstd-write`) never pulled into WASM. Because `sim-core` implements `Pcg32` directly, `sim-*` avoids `rand`/`getrandom` completely on `wasm32`.

```toml
[workspace]
resolver = "2"
members = [
  "crates/sim-core", "crates/sim-data", "crates/sim-api", "crates/sim-character",
  "crates/sim-dao", "crates/sim-combat", "crates/sim-state", "crates/sim-world",
  "crates/sim-events", "crates/sim-session", "crates/sim-bridge", "crates/sim-cli",
  "crates/sim-oracle-tests", "desktop-napi",
]
default-members = [
  "crates/sim-core", "crates/sim-data", "crates/sim-api", "crates/sim-character",
  "crates/sim-dao", "crates/sim-combat", "crates/sim-state", "crates/sim-world",
  "crates/sim-events", "crates/sim-session", "crates/sim-bridge", "crates/sim-cli",
  "crates/sim-oracle-tests",
]

[workspace.package]
edition = "2024"
rust-version = "1.100.1"
license = "UNLICENSED"

[workspace.dependencies]
serde = { version = "1.0", features = ["derive"] }
serde_json = { version = "1.0", features = ["preserve_order"] }      # deterministic key order
rmp-serde = "1.3"
lz4_flex = { version = "0.11", default-features = false, features = ["frame", "std"] }
ruzstd = "0.7"                                                      # pure-Rust Zstd decode (WASM+native)
flate2 = { version = "1.1", default-features = false, features = ["rust_backend"] }
zstd = "0.13"                                                       # OPTIONAL native-only write feature
indexmap = { version = "2", features = ["serde"] }
rustc-hash = "2"
slotmap = { version = "1", features = ["serde"] }
smallvec = { version = "1", features = ["serde"] }
bitflags = { version = "2", features = ["serde"] }
libm = "0.2"                                                        # cross-platform deterministic f64 math
thiserror = "2"
schemars = "1"                                                      # Draft 2020-12 JSON Schemas
ts-rs = { version = "12", features = ["indexmap-impl", "no-serde-warnings"] }
bytemuck = { version = "1", features = ["derive", "min_const_generics"] }
rayon = "1.10"                                                      # gated behind sim-combat/parallel
wasm-bindgen = "0.2"                                                # sim-bridge wasm32 only
js-sys = "0.3"                                                      # sim-bridge wasm32 only
clap = { version = "4.5", features = ["derive"] }                   # sim-cli only
proptest = "1"                                                      # dev-deps only
napi = { version = "3", default-features = false, features = ["napi9", "async", "serde-json"] }
napi-derive = "3"
napi-build = "2"
steamworks = "=0.13.1"                                              # desktop-napi only (exact pin)

[workspace.lints.rust]
unsafe_code = "forbid"          # sim-core..sim-session & sim-cli inherit forbid; sim-bridge & desktop-napi override to "deny" with scoped #[allow] for Pod/FFI
missing_docs = "warn"
elided_lifetimes_in_paths = "warn"

[workspace.lints.clippy]
unwrap_used = "deny"            # test modules opt-in allow via #[cfg_attr(test, allow(...))]
expect_used = "deny"
panic = "deny"
todo = "deny"
unimplemented = "deny"
float_cmp = "warn"
disallowed_types = "deny"
disallowed_methods = "deny"

[profile.dev]
debug = "line-tables-only"
[profile.dev.package."*"]
opt-level = 2                   # fast sim-data/fight tests in dev

[profile.release]
lto = "thin"
codegen-units = 1
opt-level = 3

[profile.release-node]          # MANDATORY for desktop-napi: catch_unwind requires unwind!
inherits = "release"
panic = "unwind"
strip = "symbols"

[profile.release-wasm]
inherits = "release"
opt-level = "s"
lto = true
panic = "abort"
```

### 1.3 Determinism Bans (`v2/clippy.toml`), Linker (`v2/.cargo/config.toml`) & Repo Guards

- **`v2/clippy.toml` (enforced across `sim-core..sim-session`, `sim-bridge`):**
  - `disallowed-types`: `std::collections::HashMap`, `std::collections::HashSet`, `std::time::SystemTime`, `std::time::Instant`, `std::rc::Rc`, `std::cell::RefCell` (forbid non-deterministic iteration, wall clocks, and runtime-checked borrow graphs).
  - `disallowed-methods`: `std::fs::*`, `std::env::*`, `f64::sin`, `f64::cos`, `f64::tan`, `f64::exp`, `f64::ln`, `f64::log2`, `f64::log10`, `f64::powf`, `f64::cbrt` (require `libm::*` wrappers in `sim_core::math` so MSVC/glibc/WASM match to the last ULP), `rand::thread_rng`, `rand::rngs::OsRng`.
  - Custom AST check in `v2_check.py --ci`: ban `.unwrap_or_default()` on `WorldDB` entity lookups (must return `Result<_, SimError::MissingEntity>`), ban `#[derive(Tsify)]`, ban `budget_ms_override` / wall-clock tick budgets.
- **`v2/.cargo/config.toml`:**
  ```toml
  [build]
  rustc-wrapper = "sccache"
  [target.x86_64-pc-windows-msvc]
  linker = "lld-link"   # Scope +crt-static strictly to desktop-napi release build (avoids proc-macro/test CRT conflicts)
  [target.x86_64-unknown-linux-gnu]
  linker = "clang"
  rustflags = ["-C", "link-arg=-fuse-ld=lld"]
  [target.wasm32-unknown-unknown]
  linker = "rust-lld"
  ```
- **Repo Isolation Guards:**
  - `v2/.gdignore` — empty marker file so Godot 4.7.1 never scans/imports `v2/` (preserves `oracle-ref-v1` cleanliness).
  - `.gitattributes` (repo root append): `v2/** text eol=lf` + `v2/**/*.png -text !eol` + `v2/**/*.node -text !eol` + `v2/**/*.wasm -text !eol`.
  - `v2/pnpm-workspace.yaml`: `packages: ["apps/*", "packages/*"]` (pins `apps/web`, `apps/desktop`, `packages/bridge-types`).

---

## 2. Simulation Core & Persistence Architecture

### 2.1 `WorldDB` Disjoint-Borrow Arenas, Hot/Cold SoA & `MutationBatch` (`sim-state`)

Legacy `world_db.gd` grew to 9,332 LOC because GDScript needed 20+ shadow `Packed*Array` mirrors to work around `Dictionary` overhead and GDExtension marshaling. In Rust `sim-state`, **one authoritative `WorldDB`** replaces all shadow mirrors:

- **Determinism-Safe Maps (`sim-core`):**
  - `LookupMap<K, V>`: zero-overhead newtype around `FxHashMap<K, V>` that **omits `.iter()`, `.keys()`, `.values()`, `IntoIterator`** — O(1) lookup speed with compile-time impossibility of non-deterministic iteration.
  - `OrdMap<K, V>`: `IndexMap<K, V, BuildHasherDefault<FxHasher>>` for insertion-ordered tables (exact parity with Godot `Dictionary` insertion order in `world_db.gd:42`) or `BTreeMap` where sorted keys are canonical.
- **Typed Generational & Monotonic IDs (`sim-core`):** `PersonId(u32)`, `SectId(u16)`, `ProvinceId(u16)`, `RegionId(u16)`, `PlaceId(u16)`, `ClanId(u16)`, `BeastId(u32)`, `ItemId(u32)`, `EventId(u32)`, `ArcId(u32)`, `TieId(u32)`, `AuctionId(u32)`, `DefId<T>(u32)`. Every table maintains Godot-compatible string-prefix roundtrip mapping (`"p"`, `"s"`, `"l"`, `"r"`, `"i"`, `"e"`, `"q"`, `"y"`, `"w"`, `"m"`, `"k"`, `"t"`, `"v"`, `"f"`, `"u"`, `"a"`, `"g"`, `"d"`, `"b"`, `"h"`, `"c"`, `"x"`) in a bidirectional `IdBiMap` for legacy save import and UI deep links.
- **Hot/Cold `PeopleTable` + Exact Living Insertion Order:**
  - Standard `SlotMap` reuses freed slots in LIFO order, breaking Godot's `_living` insertion-order RNG and `f64` purse sum order. Therefore `PeopleTable` pairs a `SlotMap<PersonKey, PersonSlotIdx>` with:
    - `hot: Vec<PersonHot>` (`<= 64 B` cache-line struct: `age: f64`, `linh_thach: f64`, `prov: f32`, `stone_boost: f32`, `lifespan_bonus: f32`, `realm_index: u8`, `stage: u8`, `flags: PersonFlags`, `sect_id: Option<SectId>`, `place_id: PlaceId`, `region_id: RegionId`, `owner_id: Option<PersonId>`, `parent_id: Option<PersonId>`). All 5,000 living cultivators occupy **~320 KiB** (fits inside L2 cache!).
    - `cold: Vec<PersonCold>` (name, `LinhCan`, `DaoDoAlloc`, `WayAlloc`, `TraitSet`, `CultivationState`, `techniques`, `memories`, `agency`, `biography_refs`).
    - `living_order: Vec<PersonId>` — exact insertion order of living non-compacted people (stable-compacted during Spring S11).
- **Disjoint Field Borrows:** `WorldDB` exposes top-level public table fields (`people`, `sects`, `places`, `regions`, `provinces`, `items`, `events`, `ratings`, `standing`, `world_meta`, `money`, `markets`, `ties`, `event_state`, `quests`, `auctions`, `great_projects`, `indices`) so passes borrow `(&db.places, &db.sects, &mut db.people)` natively with zero `RefCell` and zero cloning.
- **`MutationBatch` & Authoritative Index Maintenance:**
  - Pure domain crates (`sim-character`, `sim-dao`, `sim-combat`) and read-only evaluators (`NpcAgencyEngine::eval`) return a `MutationBatch { ops: Vec<MutationOp> }`.
  - `WorldDB::apply_batch(&mut self, batch: MutationBatch) -> Result<BatchReceipt, SimError>` executes ops sequentially and updates all secondary indices (`owner_ix`, `tie_ix`, `tie_hook_dirty`, `lost_ix`, `relic_ix`, `clan_ix`, `dead_uncompacted`, `colony_holders`, `actor_claims`) atomically — eliminating stale-index drift by construction.

### 2.2 `MoneyLedger` & Off-Ledger Auction Escrow (`sim-state::ledger`)

- **Holders:** `MoneyHolder::{Sect(SectId), Npc(PersonId), Pool(MarketId), Stash(MarketId), Player}`.
- **Conservation Invariant (Formula H / `AC-RE-07`):** `ΔM = sum(minted) - sum(burned) - player_net` with `|gap| < 1e-5`. `MoneyLedger<'a>` mutably borrows only the balance tables + `MoneyBooks`, pre-validating target existence before debiting source, clamping `transfer_above_floor(from, to, amt, floor)` by construction, flooring player transfers to whole `i64` stones, and bounding `"divine"`/`"god_spawn"` ops to `MAX_DIVINE_STONES_PER_OP = 1_000_000.0`.
- **Exact `money_in_world()` Accumulation Order:** Sums `sects.treasury` -> `people_hot` purses in exact `living_order` (masking out `is_player` before summing rather than subtracting later -> 0-ULP parity with `money_ledger.gd:486`) -> `money` pools/stashes.
- **Off-Ledger Auction Escrow (`reserved_listing_fee` & `Mode 4b`):**
  - Consigning a player lot locks `reserved_listing_fee: i64` off the player's spendable purse into `AuctionLot.reserved_listing_fee` (outside `M`, tracked in `EscrowReceipt`).
  - During `Mode 4b` clearing (`market_auctions_clearing.gd:1541`), **strictly inside Lot `i`'s settlement**, `ledger.restore_lot_escrow(&mut lot)` credits `reserved_listing_fee` back to `Player` and zeroes `lot.reserved_listing_fee` *before* debiting settlement/burn fees. Cancellation, detach-to-observer (`ADR-0017 D1.4`), and death sweeps call the exact same `refund_pending_lot_escrow` helper, making double-refunds or leaked stones unrepresentable.

### 2.3 Pure Domain Crates (`sim-character`, `sim-dao`, `sim-combat`)

- **`sim-character` (Pure):**
  - `StatSheet` + `StatProvider` trait (`LinhCan`, `RealmLadder`, `Traits`, `Items`/`SetBonuses`, `Beasts`, `CongPhap`, `DaoDo`, `Ways`, `Ties`) producing order-independent `Breakdown` DTOs (`ADR-0013`).
  - Crafting formulas (`alchemy`, `spirit_herbs` Formula B age-to-element value, `refinery`, `formations` 50 diagrams, `talismans`/`phu_bao`) return `Result<CraftPlan, SimError>` (zero direct `WorldDB` mutation).
- **`sim-dao` (Pure):**
  - **Dao Do v5 (`ADR-0004`):** Immutable `Arc<DaoDoGraph>` loaded from `dao_do_map.json` — strictly validates **`8,066` nodes / `8,933` edges / `70` effect nodes** at startup. Pure `DaoDoAllocator` computes BFS reachability, respec diffs, cluster masteries, and artifact side-trees, returning `DaoDoPlan`.
  - **301-Way (`ADR-0016`):** Immutable `Arc<WayGraph>` — validates **`44,599` nodes / `60,251` edges** across 301 Ways with shared pool accounting and `not_run` / `approx` metadata tags preserved for UI and oracle checks.
- **`sim-combat` (Pure, `parallel` feature -> `rayon`):**
  - Direct Rust port of `native/fight_core/src/fight_engine.hpp` (`f64` only, `libm` math, `Pcg32` RNG, bitmask sparse status reset on reusable `FightWorkspace` -> zero heap allocs per batch fight!).
  - Single unified engine (`ADR-0001`/`0015`): headless ranking, tribulation wave runner, and interactive playback frame emitter invoke the **exact same `Fight::run()` loop** (recording replay frames only when `FightOptions::record_replay` is set).
  - **3-Tier Combat Parity Support:** Supports `fixed_order = true` + injected RNG stream (Tier A `<= 1e-9` exact trace), per-effect probe hooks across all **70** Dao Do effects + **379** trigger-action pairs + **633 `not_run`** skip checks + `extra_elements >= 0.15` + `settle_talismans` draw order + 4-phase `defeat_check` (Tier B causal delta), and full-RNG batch ranking (Tier C `±1.5%` Wilson 95% CI + KS test).
  - **Deterministic `rayon` Rankings (`ADR-0003`):** Parallel batch fights execute over immutable `&[Matchup]` slices with per-matchup deterministic seeds `(season_seed, a_id, b_id)`, collect `Vec<MatchResult>` in index order, and fold rating updates sequentially -> **bit-identical ratings between single-threaded WASM and multi-threaded native!** Pin canonical parity budgets explicitly (`2,400` live `observer_mode.json` vs `6,000` stress benchmark, reported separately).

### 2.4 `WorldTicker` (`S0_auctions..S11_prune`), `sim-world`, `sim-events`, `sim-session`

- **`sim-world`:** Passive world rules (`705` provinces across `20` regions, `MapProduction`, `WorldEconomy`, `WorldMoney`, `MarketAuctions`, `SectPolitics`, `CaveAbode`, `GreatProjects`, `TieTick` 7 deterministic passes sorted by numeric `_id_key(id)` with dirty-marked `hook_pass`, `BuildGenerator`, `build_stat_sheet`, `rating_bg_compile`, `WorldBuilder`).
- **`sim-events`:** Event Engine (`342` stories / `1,112` events, sharded loader), `QuestService`, `InteractionService` (trait verbs + templated narrator; `#29 narrative_llm` dropped).
- **`sim-session`:** Owns `GameSession` (`ADR-0006` facade), `GameQuery` (276 read-only queries), `NpcAgencyEngine`, `GodModeOps` (25 interventions + 10 Story Seeds + 3-slot divine checkpoint ring), `MetaProfile`, `ItemCardBuilder`, `Persistence`, and **`WorldTicker`** executing the verified live sequence:
  1. **`S0_auctions`** (in `GameSession::advance_season` **strictly before** `season += 1`!): auto-resolve open Periodic Auctions (`game_session.gd:1684`).
  2. Clock increment -> **`S1`** (`abs_season`, `Ties::set_now`, `MoneyLedger::open_season`).
  3. **`S2_spring`** (Spring: `decay_lost`, `TalentPlace::recompute`) -> **`S2_people`** (age, trait fade, waning/old-age death + inheritance, stage-up, breakthrough + KD/HT macro bands).
  4. **`S3_sects`** -> **`S4_admission`** -> **`S4b_beasts`** (trace slot) -> **`S5_duels`** (lethal roll + protected-bond guard + watched spectator replay).
  5. **`S6`** (`S6_map_prod -> S6_provinces -> S6_abode -> S6_beasts -> S6_map_change`).
  6. **`S7`** (`S7_economy -> S7a_money -> S7b_auctions`).
  7. **`S8` Pre-pass** (`cleanup_stale_actor_claims` on `w_npc_arcs.actor_claims`, `ADR-0017 D5.1`) -> **`S8`** (`S8_interaction -> S8_event_engine -> S8_scripted -> S8_cast_life -> LivingEraChronicle -> S8_evergreen -> S8_marriages`).
  8. **`S8.3_agency`** (`eval -> travel -> coloc -> arcs/milestones` honoring `actor_claims`) -> **`S8_natal_sync`**.
  9. **`S8b_ties`** (7-pass numeric `_id_key` `TieTick`) -> **`S9_traits` / `S10_news`** -> **`S10b_dynamic_ages`** (annual Spring pass).
  10. **`S11_prune`** (4-season staggered compaction: Spring dead strangers + old events + watch-retained; Summer mundane item GC + expired event state; Autumn 4-yr sharded NPC item clutter + dead-kids sweep; Winter 4-yr sharded dead cast slimming + old auction pruning) -> Post-tick player refund/sect/beast sync.

### 2.5 `FrontendBlock` (ADR-0007), String-Persisted `DefId<T>`, & Bounded Persistence

- **`FrontendBlock` (9 Top-Level Keys + 19 `observer_auto_pause` Sub-Keys):**
  - Persisted strictly outside simulation state (`save_doc.frontend`); editing `FrontendBlock` never alters the sim state hash.
  - **9 keys:** `outliner_pins`, `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`, `observer_last_run_speed` (`1x|4x|10x`), `observer_auto_pause` (**19 sub-keys:** `preset` [`quiet|story|everything|custom`], `spoiler_safe_duels: bool`, plus all **17** boolean triggers from `observer_mode.json`), `observer_drawer_open`, `map_traveler_filter { mortal, observer }`, `observer_map_lens` (10 allowlisted IDs, default `"sect_realms"`, accepts legacy `"map_lens"` alias).
  - **Per-field lossy decode:** Each field validates independently against `observer_mode.json` (`presets.story` canonical defaults, resolving the live `watched_npc_major_bond` / `world_catastrophe_or_cycle` drift in `map_save_coordinator.gd:44`); corrupt frontend JSON falls back field-by-field and **never** fails sim load. Continue-mode succession clears **only** the 3 mortal keys (`focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`).
- **String-Persisted `DefId<T>` (`sim-data`):**
  - `DataRegistry` loads all **88 active JSONs** natively supporting both flat `<stem>.json` and sharded `<stem>/_shard_manifest.json` (`_meta.json` + ordered `shards[]`, `concat_list(unique_key)` / `merge_dict`, strict dual-existence rejection, ignoring `l10n/` and `archive/`), plus optional `override_dir` overlay seam and `sim-cli export-schemas` (`schemars` v1 Draft 2020-12 -> `v2/schemas/`).
  - Startup interns canonical string IDs into dense `DefId<T>(u32)` inside `Arc<GameData>`. **Never serialize raw `DefId<T>(u32)` to disk** — saves serialize a save-local `string_table: Vec<String>` + canonical string IDs; `agent_phase_id` hashes stable string IDs, never slot indices.
- **Native + WASM Bounded Save Format (`TTV2`) & Legacy Godot Reader:**
  - **Envelope (`TTV2`):** `magic: [u8; 4] ("TTV2") | version: u8 (1) | codec: u8 (1=LZ4-frame, 2=Zstd, 3=Gzip) | flags: u16 | uncompressed_len: u32 | crc32: u32 | payload`.
  - **Default Write Codec:** `rmp-serde::to_vec_named` (schema-evolution-safe named maps) + **`lz4_flex` pure-Rust frame compression** (`codec = 1`) -> ~4.5 MiB Y200 save, **`<= 15 ms` save / `<= 25 ms` load** (4–6× faster than 100 ms target), **100% byte-identical across native & `wasm32`**, zero C dependencies!
  - **Zip-Bomb & OOM Defense:** Enforce `MAX_COMPRESSED_BYTES = 64 MiB` before read, `MAX_DECOMPRESSED_BYTES = 256 MiB` via streaming `reader.take(MAX + 1)` (error if byte `MAX + 1` exists), and a custom **`BoundedDeserializer`** wrapping `rmp_serde::Deserializer` enforcing **`max_depth <= 1024`** and **`max_seq_len <= 2_000_000`** -> every adversarial input returns `Err(SimError::CorruptSave)`, zero panics/OOMs.
  - **Atomic Write (`desktop`):** `<dst>.tmp` -> `fsync` -> `<dst>.swap` backup-swap protocol matching `SaveStore`, plus `meta/<slot>.json` sidecar stamped with `(version, map_version, provinces_version, world_data_version, save_mtime, save_size)` for fail-closed load menu listing.
  - **Early Godot Save Importer (`sim-session::persistence::legacy_godot`):** Detects magic bytes (`TTDB` v1 `var_to_bytes`+Zstd, `TTDB` v2 `TKV2`+Zstd via pure-Rust `ruzstd`, RFC 1952 `0x1F 0x8B` gzip-JSON via `flate2/rust_backend`, or plain UTF-8 JSON), enforces the same `64/256 MiB` & depth `1024` bounds, rejects Godot save v2 (`300-level ladder`), resolves `_tech_pool`/`_tech_defs` `_tref` interning, and upgrades valid v3 saves cleanly into `GameSession`.

---

## 3. Bridge, Electron, WASM & Steam Architecture

### 3.1 `ts-rs` v12 Sole DTO Pipeline & Hot `bytemuck` `FRAME_LAYOUT` (`sim-bridge`)

- **Sole DTO Source of Truth:** `sim-api` derives `#[cfg_attr(feature = "ts-export", derive(ts_rs::TS))]` with `#[ts(export_to = "../../packages/bridge-types/src/generated/")]`. `cargo test -p sim-bridge export_bindings` regenerates `v2/packages/bridge-types/` + barrel `index.ts`; `v2_check.py --ci` asserts zero git diff.
- **Hard Wire-Safety Rules:**
  - **ZERO `#[derive(Tsify)]`** (avoids `Option`/`BTreeMap`/`i64` divergence & `RUSTSEC-2025-0048`).
  - Tagged enums (`#[serde(tag = "type")]`) **MUST** use struct or unit variants only (no tuple variants — avoids `ts-rs` v12 panics).
  - 64-bit seeds/RNG states (`seed`, `rng_seed`, `rng_state`) serialize as `String`; integers provably within `±2^53 - 1` use `#[ts(type = "number")]`.
- **WASM Serialization (Opinionated Choice):** Instead of `serde-wasm-bindgen` (slow JS↔WASM boundary chatter on 5,000-row queries and divergent `Map`/undefined semantics), `sim-bridge` WASM exports exchange **UTF-8 JSON strings / `Uint8Array` bytes** (`serde_json` -> `JSON.parse` SIMD fast path in V8/SpiderMonkey/JSC). Result: **100% identical wire JSON between Electron and WASM**, matching `ts-rs` types exactly!
- **Hot Render Buffers (`bytemuck`, zero-padding `#[repr(C)]`):**
  ```rust
  #[repr(C)]
  #[derive(Copy, Clone, bytemuck::Pod, bytemuck::Zeroable)]
  pub struct MapTravelerVertex { // 32 B, 0 padding
      pub x: f32, pub y: f32, pub target_x: f32, pub target_y: f32,
      pub person_slot: u32, pub flags: u32, pub realm_tier: u16, pub hook_code: u16,
      pub rgba: u32,
  }
  #[repr(C)]
  #[derive(Copy, Clone, bytemuck::Pod, bytemuck::Zeroable)]
  pub struct DaoDoNodeInstance { // 32 B, 0 padding
      pub x: f32, pub y: f32, pub scale: f32, pub glow: f32,
      pub node_id: u32, pub atlas_uv: u32, pub state_flags: u32, pub rgba: u32,
  }
  #[repr(C)]
  #[derive(Copy, Clone, bytemuck::Pod, bytemuck::Zeroable)]
  pub struct FightVfxInstance { // 48 B, 0 padding
      pub origin_x: f32, pub origin_y: f32, pub target_x: f32, pub target_y: f32,
      pub t_start_ms: f32, pub duration_ms: f32, pub intensity: f32, pub seed_phase: f32,
      pub emitter_kind: u16, pub element_id: u16, pub side_flags: u32,
      pub primary_rgba: u32, pub accent_rgba: u32,
  }
  const _: () = assert!(core::mem::size_of::<MapTravelerVertex>() == 32
      && core::mem::size_of::<DaoDoNodeInstance>() == 32
      && core::mem::size_of::<FightVfxInstance>() == 48);
  ```
  Compile-time `size_of` + `offset_of!` assertions generate `FRAME_LAYOUT` constants exported into `packages/bridge-types/src/frameLayout.ts`. Zero ad-hoc byte offsets in TypeScript.

### 3.2 `desktop-napi` Threading, `MessageChannelMain` & Zero-Sync IPC

- **Process & Thread Topology (Opinionated Choice):**
  - **Electron Main Thread (`apps/desktop/src/main.ts`):** Owns the **`steamworks-rs` 0.13.1 Steam Actor** (initialized **BEFORE `app.whenReady()`** so Steam Overlay hooks Chromium's GPU process; drives `run_callbacks()` on a `16 ms` interval). Every `extern "C"` Steam callback closure is wrapped in `std::panic::catch_unwind` (with `[profile.release-node] panic = "unwind"`). Never executes simulation ticks or disk save parsing on main!
  - **Dedicated Rust Sim Actor Thread (`"ttd-sim-actor"` inside `desktop-napi`):** Owns `GameSession` + `Arc<GameData>` behind a bounded MPSC channel; all N-API calls return `AsyncTask` Promises (sub-millisecond dispatch, zero main-thread stalls, zero double-serialization overhead of a separate `utilityProcess`, direct `rayon` pool sharing). Because the preload/renderer talks strictly over async IPC + `MessagePort`, moving the Sim Actor into an Electron `utilityProcess` later is a 1-file main-process swap if OS-level crash isolation is ever desired.
- **Hot Frame Transfer (`MessageChannelMain` / `MessagePort`):**
  - On window creation, Main creates `new MessageChannelMain()`, passes `port2` to the sandboxed Renderer (`webContents.postMessage('ttd:sim-port', null, [port2])`), and holds `port1` in Main.
  - Sim Actor emits owned `Vec<u8>` frames (`bytemuck::cast_slice` copied once into a Node `Uint8Array` / `ArrayBuffer` — **NEVER `Buffer::from_external`**, which aborts Chromium's V8 Memory Cage!), and Main transfers ownership to Renderer via `port1.postMessage(buf.buffer, [buf.buffer])`.
  - **Hard Bans (CI-enforced):** Zero `ipcRenderer.sendSync`, zero `Buffer::from_external`, zero `SharedArrayBuffer` across Electron processes (`SAB` is strictly Web/WASM Worker only under COOP/COEP, with `Transferable ArrayBuffer` as the universal zero-header default).

### 3.3 Unified Async `GameClient` & Steam / Packaging Contract

```ts
export interface GameClient {
  readonly transport: 'electron' | 'wasm-worker';
  dispatch(cmd: SimCommand): Promise<CommandResult>;
  query<K extends QueryKey>(key: K, args: QueryArgs[K]): Promise<QueryResult[K]>;
  onHotFrame(kind: HotFrameKind, cb: (buf: ArrayBuffer, seq: number) => void): () => void;
  onAudioCue(cb: (cue: AudioCue) => void): () => void;
  onSteamInput(cb: (action: SteamInputAction) => void): () => void;
  saves: SaveStoreClient; // desktop atomic fs vs browser OPFS/IndexedDB
  dispose(): Promise<void>;
}
```
- **Preload Security (`apps/desktop/src/preload.ts`):** `contextIsolation: true`, `sandbox: true`, `nodeIntegration: false`; exposes minimal typed `window.ttdBridge` (`invokeCommand`, `invokeQuery`, `attachSimPort`).
- **Steamworks & Release Packaging Rules:**
  - Call `steamworks::restart_app_if_necessary(APP_ID)` in release builds (bypassed in dev only via `TTD_DEV_NO_STEAM_RESTART=1`); ship **zero `steam_appid.txt`** in packaged artifacts.
  - **`asarUnpack`:** `**/*.node`, `**/steam_api64.dll`, `**/libsteam_api.*`, `assets/data/**`, `assets/audio/**`, `assets/art/**`, `assets/portraits/**`, `assets/map/**` (preserves SteamPipe 1 MB binary delta patches and native `dlopen`).
  - **Frozen `productName`** from Day 1 (locks `app.getPath('userData')` so Steam Cloud Auto-Cloud on `userData/saves/` never orphans saves; never write 0-byte placeholders -> prevents Proton blank Cloud overwrite).
  - **Zero `electron-updater`** in Steam builds; `app.commandLine.appendSwitch('disable-renderer-backgrounding')` enabled so Observer `10x` never throttles when unfocused; **`--in-process-gpu` strictly OPT-IN** compatibility toggle (never default -> avoids NVIDIA 560+ GPU crashes).
  - **Linux & Windows Portability:** Windows uses `+crt-static`; Linux builds against `glibc 2.17` (`--use-napi-cross` / `cargo-zigbuild`) with `$ORIGIN` `rpath` verified in CI for `libsteam_api.so`.
  - **Steam Deck:** Poll Steam Input action sets in the Rust Steam Actor and stream typed `SteamInputAction` events over `MessagePort` (never rely on Chromium's broken `navigator.getGamepads()` on Steam Deck).

---

## 4. Frontend UI, Three.js Rendering, L10n/IME & Web Audio

### 4.1 Zero-Collision Auto-Glob Routes, 42-File Window Map, `EscRouter` & Tooltips

- **Zero-Collision Auto-Glob Registry (`apps/web/src/ui/windows/registry.ts`):**
  - Each screen lives in `apps/web/src/ui/windows/<kind>/route.ts` (eager metadata: `kind`, `host`, `widthShare`, `hotkey`, `iconId`) + `index.tsx` (`React.lazy` body). `registry.ts` discovers all routes via `import.meta.glob('./*/route.ts', { eager: true })` so 8–12 parallel React lanes **never** collide on a central router file.
- **Complete 42-File `src/ui/windows/*.gd` Parity Mapping (Zero Omissions):**
  - **16 `WindowHost` Side-Panels (Z6, 20-entry browser history, Back/Forward, per-kind width shares, scroll restore, busy/locked guard, exit-fade input blocker):** `character`, `inventory`, `relationships`, `rankings`, `sect`, `provinces`, `wiki`, `codex`, `quests`, `news`, `beasts`, `market`, `barter`, `economy`, `character_finder`, `world_legends`.
  - **7 `FullScreenHost` Screens (replaces map below Z1 bar, `← Back to map`, resource pill, armed-confirm cancel):** `abode`, `dao_do`, `tribulation`, `succession`, `refining`, `talismans`, `auction` (plus `fight` full-screen playback).
  - **10 Modals / Overlays / Drawers:** `centre_window` (Z7 event cards), `focus_comparison` (Z7 travel/focus), `companion_material_picker`, `perk_picker_overlay`, `game_menu`, `god_mode_drawer`, `observer_journal_window`, `map_context_menu`, `places_panel` (+ `place_land_plate`), `text_panel`.
  - **9 Shared UI Primitives / Helpers (folded into `ui/kit/` & hosts):** `window_host`, `full_screen_host`, `game_window`, `window_ui_helpers`, `illustrated`, `item_card_view`, `build_preflight_strip`, `non_combat_vfx_fx`, `wiki_data`.
- **`EscRouter` (Pure TS Function Matching All 14 Legacy Paths in `src/ui/hud/esc_router.gd`):**
  - `pickEscAction(s: EscState): EscAction` returning exactly one consumed action from: `"settings" | "modal" | "tooltip" | "text_blur" | "panel" | "places" | "z7" | "card" | "banner" | "confirm" | "result_card" | "stop" | "exit" | "menu"`.
  - Preserves exact live precedence: `in_fight -> settings` -> `modal_open -> modal` -> (`tooltip_first` RefiningWindow unwind: focused tooltip -> `text_blur` -> open tooltip -> `confirm` -> `result_card` -> `exit`) -> focused tooltip -> `text_blur` -> focused `panel`/`places`/`z7` (`card` if `card_blocking`) -> ranked map fallback (`banner` -> `confirm` -> `tooltip` -> `stop` -> `z7`/`card` -> `panel` -> `places` -> `text_blur` -> `menu`).
- **Nested Lockable Tooltips (`ADR-0005`, `apps/web/src/ui/tooltip/`):**
  - Renders recursive `Breakdown` trees and `[[term]]` links via React Portal above Z7. Supports hover open, Q/click/dwell lock, unbounded parent→child `stack[]` with viewport edge clamping, single-layer Esc unwind, and ARIA `role="tooltip"` / `aria-describedby`.
- **Theme & Scaling (`apps/web/src/theme/`):** Semantic CSS custom properties under `[data-theme="rosewood"]` (carved rosewood `#1A0F0A`/`#24150E`, antique brass, parchment, bone), `UiScale` CSS root font scaling (floor `1280×720`, grows above `1080p`, never shrinks text), and explicit magenta-striped `PLACEHOLDER` component for missing art (never silent blank or finished-looking stand-ins).

### 4.2 L10n, Lazy Tier-2 Sidecars, `TextNorm` & Windows Unikey/EVKey IME

- **Tier-1 `.po` Catalogs (`apps/web/src/l10n/`):** Compiled at Vite build time from `assets/l10n/ui/{en,vi,zh_CN}.po` preserving `msgctxt`, `msgid_plural`, and float-safe `pluralIndex(locale, n)` (`nplurals <= 1 -> 0`, else `Math.abs(Math.abs(n) - 1.0) < 1e-6 ? 0 : 1`). Single-pass non-recursive `{token}` substitution.
- **Tier-2 Lazy Sidecars:** Loads `assets/data/l10n/<locale>/<domain>.json` on demand (LRU cap `4` locales, strictly outside `GameData`), executing `loc.gd`'s exact **6-step fallback chain** (`Overlay[L_eff]` -> `base[field_L_eff]` -> `base[field]` if `L_eff == base_locale` -> `Overlay[default_fallback]` -> `base[field]` if `!strict_missing` -> `[MISSING:domain.id.field]`) plus BBCode/`{token}`/`[[term]]`-safe `en_PSEUDO` (`««...»»`) transform.
- **Locale Gates (`ADR-0010`):**
  - `en` & `vi` (`8,574` keys / `53` overlays each): **strict `0 [MISSING:` & `0` raw `{token}`**.
  - `zh_CN` (`5,012` keys / `41` overlays, `41.5%` untranslated): gated on **fallback safety, zero raw `{token}`, clean CJK font stack (`Noto Serif SC` + system CJK fallback), zero regression vs. Godot `zh_CN`** (Beta allowlist).
- **`TextNorm` & Windows Unikey/EVKey IME Guard (`apps/web/src/ui/input/inputGuards.ts`):**
  - `TextNorm` (`to_nfc`, 67-char Vietnamese `fold`, 22 DOS reserved stems, `safe_slot_stem` with 32-bit FNV-1a fallback) canonical in `sim-core::text_norm` with matching TS helper for instant search filtering.
  - **Critical Windows Unikey/EVKey Rule:** Unikey & EVKey bypass TSF preedit and inject synthetic `Backspace` + `WM_CHAR`. Therefore `isTextInputActive(e)` returns `true` whenever `document.activeElement` is `INPUT`/`TEXTAREA`/`[contenteditable]` **OR** `e.isComposing || e.keyCode === 229`. Suppresses all single-letter hotkeys while active; first `Esc` cancels composition / blurs input (`text_blur`).

### 4.3 Imperative Three.js `SceneRenderer` + `ResourceScope` Leak Prevention

**Why Imperative Three.js (NOT React Three Fiber):** R3F adds reconciler overhead, React StrictMode double-mount GPU resource leaks, and indirect disposal that directly clashes with active Three.js `WebGPURenderer` leak bugs (`#32409`, `#35901`).

- **`SceneRenderer` Abstraction (`apps/web/src/render/SceneRenderer.ts`):**
  - Pinned Three.js minor (`0.175.x`), locked `RenderPipeline` API, **WebGL2-compatible TSL node subset (zero compute shaders)**.
  - Primary: `WebGpuSceneRenderer` (`three/webgpu` `WebGPURenderer`).
  - **1-File Fallback:** `WebGlSceneRenderer` (`WebGLRenderer` + GLSL shaders) implementing the exact same `SceneRenderer` interface — activated immediately with zero scene rewrites if Wave 0a SwiftShader/leak spike fails.
- **`ResourceScope` Zero-Leak Contract:** Every scene registers every `BufferGeometry`, `Material`, `Texture`, `RenderTarget`, `InstancedMesh`, DOM listener, and `rAF` handle via `scope.track(obj)`. `scene.dispose()` calls `scope.disposeAll()` in reverse order and resets `renderer.renderLists.dispose()`. Playwright Wave 0a/3/5 gate runs **30 mount/unmount cycles** and asserts **`0` delta** in Chromium JS HeapSnapshot `RenderObject` count and `renderer.info.memory.{geometries,textures}`.
- **3 Imperative Scenes:**
  1. **`MapScene` (`render/map/`):** Far painted campaign paper + near painted relief LOD tiles (bounded texture LRU), GPU-indexed 705-province hover/pick texture, 10 strategic lenses (`MAP_LENSES`), instanced place silhouettes + `bytemuck` `MapTravelerVertex` instanced markers, projected HTML/CSS overlay labels (**ban `troika-three-text`**).
  2. **`DaoDoScene` (`render/dao_do/`):** Renders **`8,066` Dao Do v5 nodes / `8,933` edges** (and **`44,599` 301-Way nodes / `60,251` edges**) in **`<= 6` draw calls** via baked-atlas `InstancedMesh` + batched `LineSegments`, flat spatial quadtree picking (`< 0.2 ms`), pan/zoom inertia, and projected HTML hover badges.
  3. **`FightScene` (`render/fight/`) — P4a / P4b Split:**
     - **P4a (Migration Parity Gate):** Portrait-frame fighters + full playback timeline (`1×`/`2×`/`4×`, pause, scrub) + TSL glow/ribbon/ward/hit VFX covering parameterised families for `668` arts, `57` wards, `23` bosses (clamped to **`<= 3 flashes/sec`** + `reduced_motion` support) + **replaceable `FighterVisualSlot` interface** (`mountSide`, `onCombatEvent`, `setTime`, `dispose`) + React/CSS Formation Diagram Editor (`50` diagrams).
     - **P4b (Post-Cutover Content Drop):** Drop-in `LivingPaintedFighterSlot` (Style C default / Chibi A toggle, 5,420-image batch, D1–D8) plugging cleanly into `FighterVisualSlot` with zero edits to playback/VFX/timeline.

### 4.4 Full Web Audio 5-Bus Parity (`apps/web/src/audio/`)

- **Audio Graph:** 5 gain buses (`Master`, `Music`, `Ambience`, `SFX`, `UI`) -> `MasterGain` -> `DynamicsCompressorNode` -> `destination`; `percentToDb(pct)` matches `AudioBusController` (`-80 dB` floor at `0%`).
- **Autoplay Unlock:** First pointerdown/keydown resumes `AudioContext` and replays the queued initial menu/map cue.
- **Voice Caps & Bounded LRU Caches:**
  - `AudioBuffer` LRU caches: **`16` music tracks**, **`48` SFX/UI/ambience buffers** (zero unbounded RSS growth).
  - Hard voice pools: **`8` SFX / `4` UI / `6` combat / `2+2` A/B music & ambience decks** (oldest-voice stealing on overflow).
- **Dynamic Music & Ambience (`MusicDirector`):** All **9 priority-weighted music pools** (`menu:100`, `event_special:50`, `tribulation:40`, `calamity:30`, `war:20`, `sect_theme:0(0.75)`, `map_peace:0(1.0)`, `map_peace_solo:0(0.45)`, `map_peace_medieval:0(0.35)`) + **5 ambience pools**, `min_repeat_gap` shuffle history, `4–12 s` silence gaps, click-free `setTargetAtTime` / `linearRampToValueAtTime` A/B crossfades (`2.2 s` / `0.9 s` interrupt), and `MusicPlayerWidget`.
- **`CombatSfxMixer`:** Reads `sfx_recipes.json` 4-layer stems (`cast`, `elem`, `impact`, `resonance`), private presentation-only `±3%` pitch jitter, `50 ms` (`40–60 ms`) per-key anti-spam cooldown, `1×`/`2×`/`4×` delay compression, Tier-3 music ducking (`-9 dB` at `1×`/`2×`, `-2 dB` at `4×`, `60%` hold / `40%` release), and scrub-safe immediate silence + duck restore.

---

## 5. Test-First Oracle, Mutation Gate & Agent Ops

### 5.1 Pre-Freeze Bug Rulings & `oracle_deviations.json`

Before tagging `oracle-ref-v1`, obtain user sign-off on `gameplay-fun-fatigue-quad-audit-2026-12-23.md` items 1–4 and the verified live **`fight_engine.hpp:3878` Way 100× modifier scale bug** (623 nodes across 189/301 Ways storing `%` points where `fight_engine.hpp` reads decimal shares across 7 modifiers; `t23_movements_exact.json` expects `×21` for `dmg_more: 20`).
- **Zero Silent Drift Rule:** Every intentional behavioral divergence from `oracle-ref-v1` requires a signed entry in `v2/parity/oracle_deviations.json`:
  ```json
  {
    "id": "DEV-001",
    "status": "seeded_awaiting_ruling",
    "legacy_ref": "native/fight_core/src/fight_engine.hpp:3878",
    "oracle_mode": "known_godot_bug_expect_fix",
    "scope": ["combat_effects:623_way_nodes", "t23_movements_exact.json"],
    "rationale": "7 Way modifiers stored as pct points read as decimal shares (x21 vs x1.20)",
    "signed_by": null
  }
  ```

### 5.2 Wave 0a Risk-Killer Spikes (4 Concrete Go/No-Go Binaries)

| Spike | Target Proof | Pass Criterion |
|---|---|---|
| **0a-1 Steam/NAPI** | `desktop-napi` + Electron main-thread `steamworks-rs` 0.13.1 | Inits pre-`app.whenReady()`, `catch_unwind` survives intentional Rust panic without Electron abort, `+crt-static` verified (`0` `VCRUNTIME140.dll` dep), overlay hook verified. |
| **0a-2 `MessagePort`** | `MessageChannelMain` + `bytemuck` `FRAME_LAYOUT` | 10,000 frame transfers (`32 B × 5,000` entities) `< 0.5 ms` p99, `0` dropped frames, `0` V8 Memory Cage aborts. |
| **0a-3 Renderer/CI** | Playwright `--headless=new --enable-unsafe-swiftshader` | `WebGPURenderer` renders Dao Do test scene + 30 mount/unmount cycles **`0` memory delta**; if fails, flip 1-file `WebGlSceneRenderer` default immediately. |
| **0a-4 Wire/Save** | `ts-rs` v12 + WASM JSON + bounded `rmp-serde`/`lz4_flex`/`ruzstd` | TS compiles strict with 0 edits; WASM Worker executes 1 command roundtrip; 500 MiB zip-bomb & depth-2048 msgpack return `Err(SimError)` with `< 10 MiB` peak RSS. |

### 5.3 Wave 0b Direct Headless Extractors, `oracle_diff.py` & Gate 0.5 Mutation Test

All extractors invoke tagged `oracle-ref-v1` with **`TTD_DISABLE_DATA_CACHE=1`** and isolated clean `user://` (NO `terminal_app.gd` hacks, NO `crawl_ui.gd` PNG hacks):
1. **`export_data_summary.py`:** Digests all **88 active + 147 `l10n/` (`en=53`, `vi=53`, `zh_CN=41`) + 1 `archive/` = 236 JSONs**, checks raw duplicate keys, and captures `check_data_refs.py` cross-ref counts.
2. **`export_formula_combat_oracle.gd` (+ 62 `tests/parity` fixtures):** Emits Tier A exact traces (`fixed_order=true`, `<= 1e-9`), Tier B causal deltas (all **70** Dao Do effects + **379** trigger-action pairs + **633 `not_run`** skip checks + `extra_elements >= 0.15` + `settle_talismans` + 4-phase `defeat_check`), and Tier C ranking distributions (`±1.5%` Wilson 95% CI + KS test on `t_ms`/HP).
3. **`export_oracle.gd` (Single-Step Transition Vectors):** Drives `GameSession`/`GameQuery`/`MoneyLedger` directly over all **107 UI-dispatched actions** (`map_window_router.gd`) + observer/god-mode ops, recording canonical `pre_state_hash -> cmd -> post_delta + invariants` (eliminates brittle multi-turn RNG cascade diffs).
4. **`soak_envelope.json`:** All **35 soak pass checks** seeded from `production/qa/evidence/grand-sim-v2/cycle15-reports/` + 1 fresh `AC-OG-25` run (`ratings=on`, `|gap| < 1e-5`, reporting `2,400` live & `6,000` stress budgets separately).
5. **`ui_contract.json`:** Generated from `map_screen.gd:2275,2543`, `map_window_router.gd`, `esc_router.gd`, and `crawl_ui.gd` (all 22+ screens/overlays, controls, hotkeys, 14 Esc paths, 20-entry history, l10n keys — zero Godot pixel bounds) + targeted Vulkan baseline PNGs from existing `capture_*.gd`.

- **`v2/tools/oracle_diff.py`:** Computes SHA-256 of `oracle-ref-v1` HEAD, native DLLs, and `assets/data/`; **refuses to run on any mismatch**. Compares `sim-cli` outputs against oracle packs, applying ONLY user-signed `oracle_deviations.json`.
- **Gate 0.5 Mutation Test (20 Real Historical Bugs):** In a scratch Godot worktree, re-inject **20 concrete bugs** across every subsystem: (1) `fight_engine.hpp:3878` `dmg_more` 100× scale, (2) `extra_elements` `<0.15` conversion threshold, (3) `settle_talismans` draw order flip, (4) `defeat_check` phase 2/3 swap, (5) `not_run` effect accidentally executing, (6) `MoneyLedger` double-refund on `reserved_listing_fee`, (7) `MoneyLedger` transfer crediting invalid target, (8) `S0_auctions` running after `season += 1`, (9) `TieTick` lexicographic instead of numeric `_id_key` sort, (10) `S2_people` aging dead/player record, (11) `actor_claims` stale claim not cleaned pre-S8, (12) `FrontendBlock` clearing `outliner_pins` on Continue, (13) `FrontendBlock` corrupt field aborting sim load, (14) `DefId` index serialized instead of canonical string, (15) `agent_phase_id` hashed on slot index, (16) `observer_watched` altering sim RNG stream, (17) `Breakdown` modifier order dependence, (18) `TextNorm` NFD combining mark miss, (19) `EscRouter` `tooltip_first` wrong priority, (20) `SaveStore` ignoring `MAX_DECOMPRESSED_BYTES`. **Exit rule:** All 20 must turn the oracle RED (or receive 1–2 strictly separated Track B QA lanes to close the blind spot before Gate 0 passes).
- **Leak-Proof Fresh-Seed Gate Holdout:** Zero static holdout fixtures checked into git. At Gates 2a, 3, 4, and 5, `oracle_diff.py --fresh-holdout` draws fresh seeds, executes both `oracle-ref-v1` Godot and `v2` `sim-cli` in temp dirs, and enforces 100% parity.

### 5.4 `v2_check.py`, 471-Suite Manifest & Parallel Agent Ops

- **Two-Speed `v2/tools/v2_check.py`:**
  - **Fast Inner Loop (`< 15 s`):** Changed-crate `cargo check` + `cargo clippy`, `pnpm -C v2/apps/web exec tsc --noEmit`, file-size check (`<= 800` LOC warn / `<= 1,200` LOC hard fail excl. `#[cfg(test)]`; `1,500` waiver for pure DTO/match/CSS tables), protected-path lock check.
  - **`--ci` Gate Mode:** `--workspace` native check/clippy/nextest, `cargo check --target wasm32-unknown-unknown -p sim-bridge`, `ts-rs` diff (`git diff --exit-code v2/packages/bridge-types`), `cargo deny`/`audit`, lossless 88-JSON roundtrip, static ban scanner (`HashMap`, `SystemTime`, `Instant`, `sendSync`, `Buffer::from_external`, `Tsify`, `unwrap_or_default` on entity lookups).
- **471-Suite Coverage Manifest (`v2/parity/coverage_summary.json`):** Auto-generated covering all **471 `*_test.gd` files** (including the 22 unmapped in `docs/code-map.json`), tagging each `oracle:<pack> | ported:<test_id> | glue | dropped:<reason>`. Blind Opus audits ~60 random `glue`/`dropped` rows per gate.
- **Pre-Commit / CI Lock Guard & CODEOWNERS:** Blocks unauthorized edits to `v2/crates/sim-oracle-tests/**`, `v2/tools/oracle_diff.py`, `v2/Cargo.toml` `[workspace.lints]`, `v2/clippy.toml`, and `v2/apps/web/eslint.config.*`.
- **Agent Ops & Worktree Pooling:**
  - **3 `neon-high` Domain Architects:** (A) Core/Data/Dao/Combat, (B) State/World/Events/Economy, (C) Session/Bridge/Desktop/Web/Render/Audio.
  - **4–6 pooled Rust worktree targets** (`CARGO_TARGET_DIR=v2/.targets/slot-{0..5}`, `CARGO_BUILD_JOBS=2`, shared `sccache` + `lld-link`); up to **8–12 parallel lanes** for read-only archeology (`python -I tools/qa/gd_index.py`; raw reads `> 1,500` LOC banned) and React/CSS auto-glob windows.
  - **Serial Barriers (1 Writer):** `v2/Cargo.toml`/`Cargo.lock`, `v2/pnpm-lock.yaml`, `sim-api`/`sim-bridge` ABI, `v2/parity/**`, `v2/code-map.json`, `v2/schemas/**`, `desktop-napi` builds, uncontended soak/perf runs.

### 5.5 Concrete Wave 0–5 Execution Map

| Wave | Parallel Tracks (`helium-xhigh` Lanes) | Hard Exit Gate (Numeric + Blind Opus Audit) |
|---|---|---|
| **0a** | Rulings + `oracle-ref-v1` tag; repo guards (`v2/.gdignore`, `.gitattributes`, toolchain); 14-crate scaffold + `v2/AGENTS.md` + `v2/code-map.json` + `v2_check.py`; **4 spikes** (`Steam/NAPI`, `MessagePort`, `Playwright/WebGPU`, `ts-rs/WASM/Save`). | All 4 spikes PASS; `v2_check.py --ci` green on empty scaffold; `WebGPU` vs `WebGL` fallback ruled. |
| **0b** | 5 direct extractors (`data_summary`, `formula_combat`, `oracle` 107 actions, `soak_envelope` 35 checks, `ui_contract`); **20-bug Gate 0.5 mutation test** + 1–2 Track B lanes for slips; 10–12 cluster contracts (`<= 250` lines) + 471-suite `coverage_summary.json`; lock hook. | 20/20 mutants caught (or signed Track B fix); `oracle_diff.py` self-baseline clean; **Blind Opus Gate 0 PASS**. |
| **1** | **Rust:** `sim-core`, `sim-data` (88 JSONs + `_shard_manifest` + `schemars`), thin record shells in `sim-character`/`sim-dao`, `sim-api` skeleton, `sim-state` (`WorldDB` skeleton + `MoneyLedger`), minimal `sim-session` + `sim-bridge`. **Clients:** Electron (`std::thread` + `MessagePort`) + WASM Worker + `sim-cli` executing 1 live typed command. | `data_summary.json` 100% parity; 2-run identical-seed hash parity native **and** `wasm32`; `v2_check.py` fast loop `< 15 s`. |
| **2** | **Rust (3–6 lanes):** `sim-character`, `sim-dao` (8,066n v5 + 44,599n 301-Way), `sim-combat` (fight, tribulation, `rayon` rankings), `sim-cli` (`validate-data`, `export-schemas`, `fight-bench`). **Client (3–4 lanes):** `ui_map_shell` (`MapScene` + HUD + `EscRouter` + tooltips), `theme`, `l10n` (`en`/`vi`/`zh_CN` + IME), `audio` (full 5-bus + `CombatSfxMixer`). | **3-tier combat parity PASS** (`<= 1e-9` trace, 70 effects + 379 pairs + 633 `not_run`, `±1.5%` Wilson/KS); `Breakdown` `proptest` PASS; map holds `60 FPS` native+WASM; fresh-seed holdout + **Blind Opus Gate 2a PASS**. |
| **3** | **Rust (4–6 lanes):** `sim-world` (705 provinces, economy/auctions, sects, `TieTick` 7-pass, `build_gen`, `rating_bg_compile`), `sim-events` (342 stories / 1,112 events, quests, interaction), growing `sim-session::ticker` (`S0..S11_prune`). **Client (4–6 lanes):** `ui_fight` **P4a** (portrait-frame + VFX + `FighterVisualSlot` + formations), `ui_dao_do` (`DaoDoScene` + Way), first 10 auto-glob React windows. | World/economy/sect/event single-step vectors PASS; `MoneyLedger` escrow/`Mode 4b` & `TieTick` `proptest` PASS; P4a `60 FPS` + 30-cycle **`0` memory delta**; fresh-seed holdout + **Blind Opus Gate 3 PASS**. |
| **4** | **Rust (3–4 lanes):** `sim-session` (`S8.3` agency, `god_mode`, `meta`, `item_card`, 276 queries, `TTV2` + legacy `TTDB`/gzip-JSON reader, `FrontendBlock`). **Client (6–8 lanes):** Remaining React windows (all 42 files / 22+ screens), `WindowHost` 20-entry history + `FullScreenHost`, `steamworks-rs` Cloud/Overlay/Deck, Electron unpacked packaging, production WASM bundle. | **Gate 2 (Zero Mocks):** All 107 actions PASS; **35-check 16-seed 800s soak PASS** (`off <= 2.0 s`, `compact <= 5.0 s`, `full <= 12–15 s` @ 6,000; `|gap| < 1e-5`; `AC-OG-25`, `AC-NA-07`); Y200 save/load `<= 100 ms`; headless RSS `<= 300 MiB`; adversarial save fuzz PASS; 471-suite manifest 100% mapped; fresh-seed holdout + **Blind Opus Gate 4 PASS**. |
| **5** | Full Playwright L6 matrix (22+ screens × `720p`/`1080p` × `en`/`vi` strict + `zh_CN` Beta, `0` leak delta, `<= 3 flash/s`, `reduced_motion`); Windows real-GPU RSS (`<= 1,400 MiB` tree) + manual **Unikey/EVKey `WM_CHAR`** check; real Steam Client + 3-browser WASM smoke (Chromium/Firefox/Safari); migrate legacy Python/C++ balance tools to `sim-cli`/WASM. | User sign-off -> tag `legacy-godot-4.7.1-final` -> cutover. (**P4b** living painted fighters ship post-cutover into `FighterVisualSlot` once 5,420-image batch & D1–D8 finalize.) |
