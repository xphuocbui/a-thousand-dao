# Ten Thousand Daos — v2 Complete Architecture Blueprint (Architect #2)

- **Scope:** Authoritative, implementer-ready architecture for `v2/` (side-by-side inside this repo, reading `../assets/` and `../design/`), ready for `gemini-helium-xhigh` across Waves 0–5 with zero ambiguity and maximum regression safety.
- **Frozen Reference:** Tagged Godot 4.7.1 + C++17 build **`oracle-ref-v1`** (read-only until Wave 5 cutover).
- **Verified Toolchain:** `rustc 1.100.1` (`edition = "2024"`, `rust-version = "1.100"`), `cargo 1.100.1`, `node v22.19.0`, `pnpm 10.34.10`.

---

## 0. Architectural Thesis — Opinionated Decisions & Rejected Alternatives

Every non-obvious trade-off below is locked upfront so parallel implementers never drift or debate settled choices:

| Decision | Chosen Architecture | Rejected Alternative | Why Ours Wins |
|---|---|---|---|
| **Save Compression** | Pure-Rust `lz4_flex` (`TTV2` writes) + pure-Rust `ruzstd` & `flate2(rust_backend)` (legacy `TTDB`/`.json.gz` reads) | C-linked `zstd` (`zstd-sys`) in `sim-session` | C `zstd-sys` breaks `wasm32-unknown-unknown` and adds C toolchain coupling. `lz4_flex` is 100% pure Rust, `#![forbid(unsafe_code)]`, 3–5× faster (~15–30 ms Y200 save/load vs. `<= 100 ms` budget), and emits identical bytes on desktop & WASM; `ruzstd` decodes legacy Godot Zstd saves cleanly on WASM too. |
| **`desktop-napi` Placement** | Excluded edge package (`[workspace] exclude = ["desktop-napi"]`) | Member of root `v2/Cargo.toml` workspace | Keeps `cargo check/clippy/nextest --workspace` and `--target wasm32-unknown-unknown` 100% immune to Steamworks C++ SDK headers, N-API linking, and `panic = "unwind"` vs. `panic = "abort"` profile clashes. |
| **`sim-dao` vs. `sim-character`** | Parallel siblings (shared primitives `ModOp`/`Element`/`RealmIndex`/`Breakdown` in `sim-core`) | `sim-dao -> sim-character` serial dependency | Cuts Wave 2 critical path in half: `sim-character` and `sim-dao` (8,066-node v5 + 44,599-node 301-Way) build simultaneously in disjoint Rust worktrees. |
| **DTO Generation** | `#[cfg_attr(feature = "ts-export", derive(ts_rs::TS))]` directly on `sim-api` | Duplicate mirror DTOs in `sim-bridge` OR `tsify`/`serde-wasm-bindgen` | Zero mirror-struct drift; zero `ts-rs` proc-macro compile tax during sim inner loops; eliminates `tsify-next` (`RUSTSEC-2025-0048`) and `Option`/`BTreeMap`/`i64` divergence on WASM. |
| **Desktop Sim Hosting** | Electron `utilityProcess` hosting Rust `std::thread` Sim actor + Main-process Steam actor + direct `MessagePort` | Sim thread inside Electron Main process | `MessageChannelMain` hands a direct `MessagePort` between `utilityProcess` and Renderer: 60 Hz `bytemuck` transfers bypass Main completely (zero Steam callback jitter, zero main-thread GC stalls, crash isolation). |
| **`WorldDB` Storage** | Hot/cold `SlotMap` split (`people_hot` + `people_cold`) + atomic `MutationBatch` | Raw `IndexMap<String, Value>` or 40 manual dirty-flag SoA mirrors (`world_db.gd`) | 5,000 living `PersonHot` (~112 B each ≈ 560 KiB) fit in L2 cache as the authoritative store; eliminates dirty-age/dirty-purse desync bugs by construction. |
| **Three.js Integration** | Imperative `SceneRenderer` (`WebGPURenderer` WebGL2-safe TSL + 1-file `WebGLRenderer` fallback) + `ResourceScope` | React Three Fiber (R3F) or `troika-three-text` | Deterministic GPU disposal (`0` leak delta gate), zero React reconciler overhead on 60 Hz frames, 3–5 draw calls on 8,066/44,599-node graphs, instant 1-line escape hatch if Three.js WebGPU leaks (`#32409`/`#35901`). |
| **Holdout Anti-Overfit** | Fresh seeds generated at each Wave Gate against tagged `oracle-ref-v1` | Static committed `fixtures/holdout/` files | Impossible for agents to overfit or memorize holdout seeds; zero repo bloat. |

---

## 1. Workspace, Build System & Acyclic Rust Crate DAG

### 1.1 Strictly Acyclic Crate Topology (13 Workspace Members + 1 Excluded Edge Package)

`sim-core` through `sim-bridge` (11 crates) compile cleanly on `wasm32-unknown-unknown` with `--no-default-features` and `#![forbid(unsafe_code)]`.

```mermaid
flowchart TD
    CORE["sim-core (IDs, Pcg32, FNV-1a, libm math, ModOp, Breakdown, TextNorm, TTV2 envelope)"]
    DATA["sim-data (shard manifest loader, DefId<T>, Arc<GameData>, opt schemars v1)"]
    API["sim-api (Commands, Queries, DTOs, SimError, FrontendBlock, opt ts-rs v12)"]
    STATE["sim-state (WorldDB hot/cold SlotMaps + MutationBatch, MoneyLedger)"]
    CHAR["sim-character (pure: StatSheet, linh_can, traits, beasts, cult, items, craft)"]
    DAO["sim-dao (pure: Dao Do v5 8,066n + 301-Way 44,599n CSR graphs, alloc plans)"]
    COMBAT["sim-combat (pure: Fight solver, tribulation, rankings; opt rayon)"]
    WORLD["sim-world (provinces 705, economy, auctions, sects, ties, build_gen, rating_bg_compile)"]
    EVENTS["sim-events (event engine 342/1,112, quests, interaction/voice)"]
    SESSION["sim-session (WorldTicker S0..S11_prune, agency S8.3, GameSession, GameQuery, item_card, meta, god_mode, persistence)"]
    BRIDGE["sim-bridge (ts-rs exporter, bytemuck FRAME_LAYOUT, wasm-bindgen JSON/bytes)"]
    CLI["sim-cli (native: oracle-eval, validate-data, export-schemas, export-ts, soak, fight-bench)"]
    ORACLE["sim-oracle-tests (LOCKED native: parity, 20-bug mutation, proptest, fuzz, soak)"]
    NAPI["desktop-napi (EXCLUDED EDGE: napi-rs v3 + steamworks-rs 0.13.1, panic=unwind)"]

    DATA --> CORE
    API --> CORE
    STATE --> DATA
    STATE --> API
    CHAR --> DATA
    CHAR --> API
    DAO --> DATA
    DAO --> API
    COMBAT --> CHAR
    COMBAT --> DAO
    COMBAT --> API
    WORLD --> STATE
    WORLD --> CHAR
    WORLD --> DAO
    WORLD --> COMBAT
    EVENTS --> STATE
    EVENTS --> WORLD
    EVENTS --> COMBAT
    SESSION --> STATE
    SESSION --> WORLD
    SESSION --> EVENTS
    BRIDGE --> SESSION
    BRIDGE --> API
    CLI --> SESSION
    CLI --> BRIDGE
    ORACLE --> SESSION
    ORACLE --> BRIDGE
    NAPI --> BRIDGE
```

### 1.2 Exact `v2/Cargo.toml` & Pinned WASM-Safe Dependencies (`rustc 1.100.1`)

```toml
[workspace]
resolver = "3"
members = [
  "crates/sim-core", "crates/sim-data", "crates/sim-api", "crates/sim-state",
  "crates/sim-character", "crates/sim-dao", "crates/sim-combat", "crates/sim-world",
  "crates/sim-events", "crates/sim-session", "crates/sim-bridge", "crates/sim-cli",
  "crates/sim-oracle-tests",
]
exclude = ["desktop-napi"]

[workspace.package]
edition = "2024"
rust-version = "1.100"
license = "PROPRIETARY"

[workspace.dependencies]
# Pure-Rust & wasm32-unknown-unknown compatible (ZERO C-linked crates in sim-*)
serde = { version = "1.0.219", features = ["derive"] }
serde_json = { version = "1.0.140", features = ["preserve_order"] }
indexmap = { version = "2.9.0", features = ["serde"] }
slotmap = { version = "1.0.7", features = ["serde"] }
bitflags = { version = "2.9.0", features = ["serde"] }
smallvec = { version = "1.15.0", features = ["serde"] }
libm = "0.2.11"
sha2 = "0.10.8"
crc32fast = "1.4.2"
thiserror = "2.0.12"
bytemuck = { version = "1.22.0", features = ["derive", "min_const_generics"] }
rmp-serde = "1.3.0"
rmpv = { version = "1.3.0", features = ["with-serde"] }
lz4_flex = { version = "0.11.3", default-features = false, features = ["std", "frame", "safe-decode", "safe-encode"] }
ruzstd = "0.8.1"
flate2 = { version = "1.1.1", default-features = false, features = ["rust_backend"] }
# Feature-gated / target-gated only
rayon = "1.10.0"                                         # sim-combat feature = "parallel" (off on wasm32)
ts-rs = { version = "12.0.0", features = ["indexmap-impl", "serde-compat", "no-serde-warnings"] }
schemars = { version = "1.0.0", features = ["indexmap2"] } # sim-data feature = "schema-export"
wasm-bindgen = "0.2.100"                                 # sim-bridge cfg(target_arch = "wasm32")
js-sys = "0.3.77"                                        # sim-bridge cfg(target_arch = "wasm32")
clap = { version = "4.5.35", features = ["derive"] }     # sim-cli only
proptest = "1.6.0"                                       # dev-dependencies only

[workspace.lints.rust]
unsafe_code = "forbid"
unused_must_use = "deny"
missing_docs = "warn"

[workspace.lints.clippy]
unwrap_used = "deny"
expect_used = "deny"
panic = "deny"
todo = "deny"
unimplemented = "deny"
dbg_macro = "deny"
disallowed_types = "deny"
disallowed_methods = "deny"
float_cmp = "warn"

[profile.dev.package."*"]
opt-level = 2

[profile.release]
lto = "thin"
codegen-units = 1
panic = "abort"

[profile.release-wasm]
inherits = "release"
opt-level = "s"
strip = "symbols"
```

- **Feature Matrix (Mandatory):**
  - `sim-data`: `default = ["native-fs"]`, `native-fs = []`, `schema-export = ["dep:schemars"]`.
  - `sim-api`: `ts-export = ["dep:ts-rs"]`.
  - `sim-combat`: `default = ["parallel"]`, `parallel = ["dep:rayon"]` (off on `wasm32`).
  - `sim-session`: `default = ["native-fs", "parallel"]`, `native-fs = ["sim-data/native-fs"]`, `parallel = ["sim-combat/parallel"]`.
  - `sim-bridge`: `default = []`, `ts-export = ["sim-api/ts-export", "dep:ts-rs"]`, `wasm = ["dep:wasm-bindgen", "dep:js-sys"]`.
- **Standalone `v2/desktop-napi/Cargo.toml`:** `napi = { version = "3", features = ["async", "napi8", "serde-json"] }`, `napi-derive = "3"`, `napi-build = "2"`, `steamworks = "0.13.1"`, `crossbeam-channel = "0.5"`, `sim-bridge = { path = "../crates/sim-bridge" }`. Defines **`[profile.release-node]`**: `inherits = "release"`, **`panic = "unwind"`** (required for `catch_unwind` across `extern "C"` Steam callbacks), `lto = "thin"`, `codegen-units = 1`, `strip = "symbols"`. `unsafe` allowed strictly inside `desktop-napi/src/steam_ffi.rs`.

### 1.3 Determinism Bans (`clippy.toml`), Linkers, Repo Guards & Layout

- **`v2/clippy.toml`:**
  - `disallowed-types`: `std::collections::HashMap`, `std::collections::HashSet`, `std::time::SystemTime`, `std::time::Instant`, `std::rc::Rc`, `std::cell::RefCell`.
  - `disallowed-methods`: `std::time::SystemTime::now`, `std::time::Instant::now`, `rand::thread_rng`, `rand::rng`, `rand::random`, `f64::powf`, `f64::exp`, `f64::ln`, `f64::log2`, `f64::log10`, `f64::sin`, `f64::cos`, `f64::tan`, `f64::atan2` (all transcendentals route via `sim_core::math` -> pure-Rust `libm`; `f64::sqrt` is IEEE-754 exact 0.5 ULP across x86_64/ARM64/WASM32).
  - `v2_check.py --ci` asserts zero `getrandom` in `cargo tree -p sim-bridge --target wasm32-unknown-unknown --no-default-features` and bans `std::fs` outside `sim-data::fs_loader`, `sim-session::fs_store`, `sim-cli`, and `sim-oracle-tests`.
- **`v2/.cargo/config.toml`:**
  ```toml
  [target.x86_64-pc-windows-msvc]
  linker = "lld-link"
  [target.x86_64-unknown-linux-gnu]
  linker = "clang"
  rustflags = ["-C", "link-arg=-fuse-ld=lld"]
  ```
  - `v2/desktop-napi/.cargo/config.toml`: Windows `rustflags = ["-C", "target-feature=+crt-static"]` (`static_vcruntime`); Linux `rustflags = ["-C", "link-arg=-Wl,-rpath,$ORIGIN"]` built via `cargo-zigbuild` targeting `glibc 2.17`. Enable `sccache` via `RUSTC_WRAPPER=sccache` env var (never hardcoded, so clean CI containers work).
- **Repo Guards & JS Workspace:**
  - `v2/.gdignore`: empty marker so Godot 4.7.1 ignores `v2/` completely.
  - Root `.gitattributes`: `v2/** text eol=lf` + binary rules (`v2/**/*.wasm binary`, `v2/**/*.node binary`, `v2/**/*.ttv2 binary`, `v2/**/*.png binary`).
  - `v2/pnpm-workspace.yaml`: `packages: ["packages/*", "apps/*"]` (`packages/bridge-types`, `apps/web`, `apps/desktop`).
- **Pre-Registered `v2/` Tree:** `v2/{.gdignore,AGENTS.md,Cargo.toml,clippy.toml,pnpm-workspace.yaml,code-map.json,code-map.md}`, `v2/crates/sim-*`, `v2/desktop-napi/`, `v2/packages/bridge-types/`, `v2/apps/{desktop,web}/`, `v2/parity/{<12-cluster-contracts>.md,coverage_summary.json,oracle_manifest.json,oracle_deviations.json,oracle/}`, `v2/schemas/`, `v2/benchmarks/`, `v2/tools/{oracle_diff.py,v2_check.py}`.

---

## 2. Simulation Core, State & Persistence Architecture

### 2.1 `sim-core` Primitives & `WorldDB` (`sim-state`)

- **Exact Legacy RNG & Hashing (`sim-core::rng`):**
  - `Pcg32`: exact port of `native/fight_core/src/pcg32.hpp` (`DEFAULT_INC = 1442695040888963407u64`, 2-draw `ldexp` `randf()`, plus `#[cfg(any(test, feature = "probe"))]` scripted roll injector).
  - `stable_hash(&str) -> u32`: exact 32-bit FNV-1a (`2166136261`, `16777619` over UTF-8) matching `src/core/random/rng_utils.gd`.
  - `RngStreams` (`ADR-0002`): isolated named streams (`RngStreamId`) proving stream-A perturbation leaves stream-B bit-identical.
  - `TextNorm` (`ADR-0010`): exact port of `src/core/text_norm.gd` (132-pair Vietnamese NFC composition, 67-char fold table, 22 Windows DOS reserved stems, 64-byte UTF-8 slot truncation).
- **Hot/Cold `WorldDB` Arena & Disjoint Borrows (`sim-state::world_db`):**
  - Generational `slotmap::new_key_type!` keys: `PersonId`, `ItemId`, `TieId`, `EventId`, `QuestId`, `AuctionId`, `StoryId`, `GreatProjectId`, `ArcId`. Dense index newtypes: `SectId(u16)`, `PlaceId(u16)`, `RegionId(u8)`, `ProvinceId(u16)` (`0..705`, `ADR-0008`), `ClanId(u16)`, `MarketId(u16)`.
  - **`People` Hot/Cold Split:**
    - `people_hot: SlotMap<PersonId, PersonHot>` (`age: f64`, `lifespan_bonus: f64`, `linh_thach: f64`, `power: f64`, `realm_index: u8`, `stage: u8`, `level: u16`, `sect_id: Option<SectId>`, `location_id: PlaceId`, `owner_id: Option<PersonId>`, `parent_id: Option<PersonId>`, `flags: PersonFlags` — `ALIVE | IS_PLAYER | IS_BEAST | IS_CAST | HAS_WANING | AGED_OLD | OBSERVER_WATCHED | COMPACTED`).
    - `people_cold: SecondaryMap<PersonId, PersonCold>` (canonical `string_id`, `name`, `linh_can`, `traits`, `techniques`, `dao_do_nodes`, `way_nodes`, `equipped`, `memories`, `milestones`, `agency_state`, `bt_fate`).
    - `living_order: Vec<PersonId>` mirrors `world_db.gd` `_living` insertion order; `string_to_person: IndexMap<String, PersonId>` maps canonical string IDs (`"p123"`) in O(1).
    - **No-Silent-Skip Entity API:** `WorldDB::require_person(id) -> Result<&PersonHot, SimError>` returns `Err(SimError::MissingEntity { table, id })`. `unwrap_or_default()` on required entity lookups is banned in `v2_check.py`.
  - **Disjoint Borrow Split & Atomic `MutationBatch`:**
    ```rust
    pub struct WorldTablesMut<'a> {
        pub people_hot: &'a mut SlotMap<PersonId, PersonHot>,
        pub people_cold: &'a mut SecondaryMap<PersonId, PersonCold>,
        pub ties: &'a mut SlotMap<TieId, Tie>,
        pub events: &'a mut SlotMap<EventId, WorldEvent>,
        pub items: &'a mut SlotMap<ItemId, Item>,
        pub sects: &'a mut IndexMap<SectId, Sect>,
        pub places: &'a mut IndexMap<PlaceId, Place>,
        pub world: &'a mut WorldSingletons,
    }
    pub enum MutationOp {
        DebitPurse { holder: MoneyHolder, amount: f64, cause: &'static str },
        TransferMoney { from: MoneyHolder, to: MoneyHolder, amount: f64, cause: &'static str },
        TransferItem { item: ItemId, new_owner: ItemOwner },
        SetPersonState { person: PersonId, patch: PersonPatch },
        KillPerson { person: PersonId, cause: DeathCause, killer: Option<PersonId> },
        LogEvent(NewWorldEvent),
        EnqueueTie(TieEnqueueOp),
        ClaimActors { owner: ClaimOwner, ref_id: String, actors: SmallVec<[PersonId; 4]>, until: AbsSeason },
        CaptureReplay(SpectatorReplayDescriptor),
    }
    ```
    Pure crates and S8.3/God-Mode produce `MutationBatch { ops: Vec<MutationOp> }`; `WorldDB::commit_batch(&mut self, batch, &mut MoneyLedger)` applies ops sequentially and updates all secondary indices (`items_by_owner`, `ties_by_person`, `tie_pairs`, `kids_by_parent`, `relics_unclaimed`, `dead_uncompacted`, `actor_claims`) in ONE chokepoint.

### 2.2 `MoneyLedger` & Off-Ledger Auction Escrow (`sim-state::ledger`)

- **Holder Enum:** `enum MoneyHolder { Sect(SectId), Npc(PersonId), Pool(MarketId), Stash(MarketId), Player }`.
- **Formula H Conservation (`AC-RE-07`):** `open_season()` computes `season_start_m = money_in_world()` (summing `sects` in table order, living non-player `people_hot.linh_thach` in exact `living_order`, and `Pool`/`Stash` balances) and zeroes `minted`/`burned`/`moved`/`player_net`. `transfer()` pre-validates target before debit, floors player transfers to integer stones, and updates `player_net`; `transfer_above_floor()` respects `pool_reserve_floor`. `reconcile()` enforces `|(M_now - M_start) - (minted - burned - player_net)| < 1e-5`. `begin_intervention_window()` / `check_intervention_window()` enforces `|gap_w| < 1e-5` across God-Mode ops (`divine` mint/burn capped at `1_000_000.0`).
- **Off-Ledger Auction Escrow:** Player listing fees and bid escrows live in `AuctionEscrow` (outside world `M`). Cancel/outbid/unsold executes **per-lot restore** atomically before subsequent lots; **`Mode 4b`** settlement order matches `market_auctions.gd` (`proptest` verified).

### 2.3 Pure Domain Crates (`sim-character`, `sim-dao`, `sim-combat`)

- **`sim-character` (Pure):** `StatSheet` (`ADR-0013`) over `ModifierProvider` emitting order-independent `Breakdown` (canonical bucket sum sorted by `(StatId, Bucket, SourceKey)`). Houses `linh_can`, `traits`, `beasts` + `insect_colonies`, `cultivation` (ladder, bottlenecks, `cong_phap`, `progression_edges`), `items` (factory, rarity, set-bonus providers), `crafting` (alchemy, herbs, refinery, formations, talismans).
- **`sim-dao` (Pure Sibling):**
  - `dao_do` (`ADR-0004`): Frozen v5 graph (`8,066` nodes, `8,933` edges, `70` effect nodes) as CSR adjacency (`offsets: Vec<u32>`, `edges: Vec<u32>`) in `Arc<DaoDoGraph>`, plus cluster masteries, side-trees, and pure allocator returning `DaoAllocationPlan`.
  - `way` (`ADR-0016`): 301-Way graph (`44,599` nodes, `60,251` edges) as CSR keyed by `(WayId(u16), LocalNodeIdx(u16))`, retaining `not_run`/`approx` flags.
- **`sim-combat` (Pure, `parallel` Feature-Gated `rayon`):**
  - Safe-Rust port of `native/fight_core` (`fight_engine.hpp`, `effect_runner.hpp`, `defence_path.hpp`, `build_compiler.hpp`). Reusable `FightWorkspace` (zero per-fight heap allocation in hot ranking batches).
  - Compiles all `6,051` `combat_effects.json` entries (`5,418` runnable across `379` trigger-action pairs, `633` `not_run`, `268` `approx`) into flat `CompiledEffect` enum bytecode at startup. Preserves `extra_elements >= 0.15` conversion, `settle_talismans` draw order, 4-phase `defeat_check`, `fixed_order` + scripted `Pcg32` mode (**Tier-1 `<= 1e-9`**).
  - **Way 100× `dmg_more` scale bug (`fight_engine.hpp:3878`):** Controlled strictly by pre-freeze user ruling + `oracle_deviations.json` (`DEV-001`).
  - `tribulation`: Wave solver reusing `Fight`. `ranking` (`ADR-0003`): `stride = 4`, `panel_share = 0.65`, canonical budget pinned (`2,400` live / `6,000` stress reported separately). Under `#[cfg(feature = "parallel")]`, `rayon::par_iter` uses thread-local `FightWorkspace` and **reduces Elo updates in deterministic sorted pair-index order** (0-ULP identical to 1-thread WASM).

### 2.4 `sim-world`, `sim-events`, `sim-session`, `WorldTicker` & `FrontendBlock`

- **`sim-world`:** 705 provinces / 20 regions (`ADR-0008`), world gen & depth export (`ADR-0009`), economy/markets/auctions, sects (50 active + fallen, diplomacy, wars, vassals, succession), sparse ties + 7-pass numeric `_id_key` `TieTick`, `BuildGenerator`, `rating_bg_compile`, `build_stat_sheet`, `CaveAbode`, `GreatProjects`, `Travel`.
- **`sim-events`:** Event Engine (`342` stories / `1,112` events), `Quests`, `InteractionService`, templated `DialogueVoice` (zero LLM, zero `Loc` import; returns structured l10n keys/params).
- **`sim-session` — Exact Live `WorldTicker` Order (`ADR-0014`):**
  1. `S0_auctions` (session pre-tick live auction settlement/expiry before season increment)
  2. `S1` (clock advance `abs_season`, `Ties::set_now`, `MoneyLedger::open_season`)
  3. `S2_spring` (Spring lost-item decay + `TalentPlace` recompute) -> `S2_people` (aging, trait fade/waning, mortality thermostat, stage-up, breakthroughs, beast owners)
  4. `S3_sects` (sect politics, wars, treasuries, founded sects)
  5. `S4_admission` (demographics intake & sect admission) -> `S4b_beasts` (reserved trace slot)
  6. `S5_duels` (rare world duel + spectator replay descriptor capture if `observer_watched`, zero RNG perturbation)
  7. `S6_map_prod` -> `S6_provinces` -> `S6_abode` -> `S6_beasts` -> `S6_map_change`
  8. `S7_economy` -> `S7a_money` -> `S7b_auctions`
  9. `S8` pre-pass `cleanup_stale_actor_claims` -> `S8_interaction` -> `S8_event_engine` -> `S8_scripted` -> `S8_cast_life` -> `S8_living_eras` -> `S8_evergreen` -> `S8_marriages` (Spring Y1201+)
  10. `S8_3_agency` (`ADR-0017`: eval, travel, co-location encounters, arcs/milestones; `agent_phase_id` hashed strictly on stable string IDs; `observer_watched` non-interfering per `sim_projection_hash`)
  11. `S8_natal_sync` (natal pause sync for S8-touched realm `>= 2` people)
  12. `S8b_ties` (7-pass numeric `_id_key` `TieTick`)
  13. `S9_traits` -> `S10_news` -> `S10b_dynamic_ages` (season stats, HT falls, Spring annual dynamic eras/great powers)
  14. `S11_prune` (staggered: Spring dead-stranger stubbing + event pruning; Summer dead/unowned mundane item GC + expired event state; Autumn 4-year-sharded NPC clutter + dead-kids sweep; Winter 4-year-sharded dead cast slimming + old auctions)
- **`GameSession` Facade & `GameQuery` (`ADR-0006`):** Single `dispatch(Command) -> Result<CommandResult, SimError>` covering all **107 UI-dispatched actions** (`map_window_router.gd`) returning discrete `AudioCue`/`ToastEvent`/`DirtyFlags`, plus `query(QueryRequest)` covering all **276 queries**, `item_card`, `meta` (cross-life profile), and `god_mode` (25 ops, 10 story seeds, 3-slot checkpoints).
- **`FrontendBlock` (`ADR-0007`, Exact 9 Top-Level + 19 `observer_auto_pause` Sub-Keys):**
  ```rust
  pub struct FrontendBlock {
      pub outliner_pins: Vec<String>,                                 // 1 (preserved on succession)
      pub focus_baselines: IndexMap<String, BaselineValue>,           // 2 (cleared on succession)
      pub once_per_bottleneck: bool,                                  // 3 (cleared on succession)
      pub once_per_lifespan: bool,                                    // 4 (cleared on succession)
      pub observer_last_run_speed: ObserverRunSpeed,                  // 5 (1x | 4x | 10x)
      pub observer_auto_pause: ObserverAutoPause,                     // 6 (19 sub-keys below)
      pub observer_drawer_open: bool,                                 // 7 (clamped false unless sandbox)
      pub map_traveler_filter: MapTravelerFilter,                     // 8 ({mortal, observer})
      pub observer_map_lens: MapLens,                                 // 9 (10 lenses; accepts legacy "map_lens")
  }
  ```
  - `ObserverAutoPause` carries **19 sub-keys**: `preset` (`quiet|story|everything|custom`), `spoiler_safe_duels: bool`, plus all **17** boolean triggers from `assets/data/observer_mode.json` (`watched_npc_death`, `watched_npc_duel`, `world_realm_ascension_hoa_than_plus`, `watched_sect_war_or_treaty`, `watched_sect_succession_or_rebellion`, `world_catastrophe_or_cycle`, `watched_betrayal`, `watched_npc_arc_climax`, `watched_milestone`, `watched_npc_realm_breakthrough`, `watched_npc_major_bond`, `watched_arc_stage_advance`, `world_artifact_forged_or_claimed`, `world_era_change`, `run_until_target_reached`, `era_shift`, `great_power_shift`; resolves the `watched_npc_major_bond` drift using `presets.story` as canonical default).
  - Excluded from `sim_projection_hash`; custom per-field `Deserialize` falls back per corrupt key so malformed UI prefs never fail sim load; `clear_life_scoped()` clears ONLY keys 2–4 on Continue-mode succession.

### 2.5 Shard-Native `sim-data`, String-Persisted `DefId<T>` & Bounded Persistence

- **`sim-data` Registry:** Loads all **88 active JSONs** via `DataSource` (`base_dir` + optional `override_dir`, ignoring `l10n/` and `archive/`). Supports native `_shard_manifest.json` (`_meta.json` + ordered `shards[]` with `scalar`, `concat_list(unique_key)`, `merge_dict`), rejects dual-existence (`<stem>.json` + `<stem>/_shard_manifest.json`) and cross-shard duplicate keys, validates `schema_version`/`provinces_version`/`world_data_version >= 1`, and emits 88 Draft 2020-12 JSON Schemas via `schemars` v1 (`sim-cli export-schemas`).
- **String-Persisted `DefId<T>`:** `pub struct DefId<T>(u32, PhantomData<T>);` **does NOT implement `Serialize`/`Deserialize`**. Persistence encodes a save-local `StringTable(Vec<String>)` + `StringIdx(u32)`, keeping files compact and immune to definition-order shifts.
- **`TTV2` Binary Format + Early Legacy Godot Reader (`sim-session::persistence`):**
  - **16-Byte LE Header:** `0..4`: `b"TTV2"` | `4..6`: `ver: u16` | `6`: `codec: u8` (`0=raw, 1=lz4_frame, 2=zstd_read_only`) | `7`: `flags: u8` | `8..12`: `uncompressed_len: u32` | `12..16`: `crc32: u32`. Payload: **`rmp-serde` named maps** (`to_vec_named`) + pure-Rust **`lz4_flex::frame`**.
  - **Bounded Adversarial Decoder (Layer 5 Fuzz Target):**
    1. Reject raw input `> 64 MiB` (`MAX_COMPRESSED_READ_BYTES`) before reading.
    2. Verify header `uncompressed_len <= 256 MiB` (`MAX_DECOMPRESSED_READ_BYTES`).
    3. Wrap streaming decoder (`lz4_flex::frame::FrameDecoder` / `ruzstd::decoding::StreamingDecoder` / `flate2::read::GzDecoder`) in **`Read::take(MAX_DECOMPRESSED_READ_BYTES + 1)`** -> `Err(SimError::SaveTooLarge)` on overflow.
    4. Wrap `rmp_serde::Deserializer` in **`BoundedDeserializer`** enforcing container depth `<= 1024`, max single collection `<= 1_000_000`, and max string/bytes `<= 16 MiB` **before** `Vec::with_capacity` -> zero panics/OOMs.
    5. Validate complete save (versions, `session_mode`/`playthrough_status`/`life_over`/`player_id` invariants, entity refs, `MapKnowledge`) into a fresh `LoadedSession` BEFORE mutating live state; commit disk saves via Windows-safe `<dst>.tmp` -> `<dst>.swap` -> atomic rename + orphan `.swap` recovery + 19-field `meta/<slot>.json` sidecar.
  - **Legacy Godot Save Reader (`persistence::godot_import`):** Auto-detects `TTDB` v1 (`var_to_bytes` + Zstd via `ruzstd`), `TTDB` v2 (`TKV2` + Zstd via `ruzstd`), `0x1F 0x8B` gzip-JSON (`flate2` `rust_backend`), and plain UTF-8 Godot `SAVE_VERSION == 3` JSON on both desktop and WASM. Explicitly rejects `version == 2` (300-level ladder).

---

## 3. Typed Bridge, Electron, WASM & Steam Architecture

### 3.1 `ts-rs` v12 Sole DTO Pipeline & Hot `bytemuck` `FRAME_LAYOUT`

- **Single DTO Source of Truth:** `sim-api` derives `ts_rs::TS` behind `feature = "ts-export"`; `sim-cli export-ts` writes deterministic LF-only bindings into `v2/packages/bridge-types/src/generated/`.
- **Strict ABI Hygiene (CI-Checked):**
  - **ZERO `#[derive(Tsify)]`** (`tsify-next` archived / `RUSTSEC-2025-0048`). WASM transfers identical UTF-8 JSON bytes (`serde_json`) across the Worker boundary.
  - Internally tagged enums (`#[serde(tag = "kind")]`) permit **struct or unit variants ONLY** (ban tagged tuple variants that panic `ts-rs` v12).
  - All `i64`/`u64` wire fields (`seed`, `rng_state`, `fight_seed`, `unix`) encode as decimal strings (`#[ts(type = "string")]`) to avoid JS `2^53` truncation.
- **Hot `bytemuck` Frames (`sim-bridge::frame`):**
  ```rust
  #[repr(C)]
  #[derive(Copy, Clone, bytemuck::Pod, bytemuck::Zeroable)]
  pub struct MapDynamicEntityFrame { // 32 bytes; const-asserted size_of + offset_of!
      pub entity_slot: u32, pub x: f32, pub y: f32, pub dx: f32, pub dy: f32,
      pub flags: u32, pub realm_stage: u16, pub faction_color_idx: u16, pub progress: f32,
  }
  ```
  Plus `FightRenderFrameHeader` (packed fighter telemetry/VFX cues) and `DaoDoStateBuffer` (`8,066` × `u8`). `sim-bridge` generates `packages/bridge-types/src/frame-layout.ts` (`FRAME_LAYOUT`) consumed by Three.js `DataView`/`TypedArray` readers so byte offsets can never drift.

### 3.2 Desktop (`Electron` + `desktop-napi`) & Web (`WASM Worker`) Architecture

```mermaid
flowchart LR
    subgraph Desktop["Electron Desktop Runtime"]
      MAIN["Main Process (desktop-napi SteamActor)\ninit before whenReady() · run_callbacks() · catch_unwind\nSteam Cloud · Overlay · Steam Input"]
      UTIL["utilityProcess (desktop-napi SimActor)\nDedicated Rust std::thread owns GameSession\nCrossbeam channel -> ThreadsafeFunction"]
      REND["Renderer (sandbox=true, contextIsolation=true)\nReact HUD + Three.js SceneRenderer + Web Audio\nElectronGameClient"]
      MAIN -- "MessageChannelMain setup\n+ Steam Input actions" --> REND
      MAIN -- "Lifecycle / Save flush" --> UTIL
      UTIL <-- "Direct MessagePort\n(JSON cmds + Transferable bytemuck ArrayBuffer)" --> REND
    end
```

- **Unified Async `GameClient` (`apps/web/src/client/game-client.ts`):**
  ```ts
  export interface GameClient {
    readonly runtime: "desktop" | "web-wasm";
    init(opts: BootOptions): Promise<BootSummary>;
    dispatch(cmd: Command): Promise<CommandResult>;
    query<K extends QueryKind>(req: QueryRequestOf<K>): Promise<QueryResponseOf<K>>;
    subscribeFrames(cb: (ch: FrameChannel, buf: ArrayBuffer) => void): () => void;
    subscribeEvents(cb: (ev: SimPushEvent) => void): () => void;
    saveSlot(req: SaveSlotRequest): Promise<SaveSlotResult>;
    loadSlot(slot: string): Promise<LoadSlotResult>;
    dispose(): Promise<void>;
  }
  ```
  - `ElectronGameClient` connects over the transferred `MessagePort` exposed by sandboxed `preload.ts` (zero Node APIs in React).
  - `WasmWorkerGameClient` runs single-threaded `sim_bridge_bg.wasm` in a dedicated Web Worker with IndexedDB/OPFS saves and identical `postMessage` JSON + Transferable `ArrayBuffer` framing (`SharedArrayBuffer` ring buffer strictly optional on Web when `self.crossOriginIsolated === true`, never across Electron processes).
- **Hard Bans (`eslint` + `v2_check.py`):** **BAN `ipcRenderer.sendSync`**; **BAN `Buffer::from_external`** (V8 Memory Cage abort in Electron 21+—copy once into owned N-API `ArrayBuffer` before `MessagePort` transfer); **BAN `SharedArrayBuffer` across Electron processes**.
- **Steamworks, Overlay, Deck & Packaging (`apps/desktop`):**
  - Init order: `restart_app_if_necessary(APP_ID)` -> `SteamClient::init()` -> 16 ms `run_callbacks()` timer -> `app.whenReady()` -> create `BrowserWindow`. Every `extern "C"` callback wraps its body in `std::panic::catch_unwind`.
  - Release packaging: **zero `steam_appid.txt`** (CI-verified); frozen `productName`/`appId`; zero `electron-updater` in Steam builds; `disable-renderer-backgrounding`; `--in-process-gpu` strictly **opt-in** compatibility flag; unpack `.node`, `.dll`, `.so`, `.dylib`, `assets/{data,audio,ui,map}/**` outside `app.asar` for 1 MiB Steam delta patching; Steam Auto-Cloud on `userData/saves/` only with `> 0`-byte atomic fsync guard against blank Proton writes; **Steam Input via `steamworks-rs` in Rust** (never `navigator.getGamepads()` on Steam Deck).

---

## 4. Frontend UI, Three.js Rendering, L10n/IME & Web Audio

### 4.1 Zero-Collision UI Routes, Hosts, `EscRouter` & Nested Tooltips

- **Zero-Collision Auto-Glob Routes (`apps/web/src/ui/windows/`):** Each screen lives in `windows/<kind>/route.ts`; `registry.ts` discovers routes via `import.meta.glob("./*/route.ts", { eager: true })` (metadata eager, React component `React.lazy()`), eliminating central-router merge conflicts across parallel UI lanes.
- **Complete 42-File / 23-Screen + Overlay Inventory (`src/ui/windows/*.gd`):**
  - **`WindowHost` (Z6 Side Panels, 16 screens):** `character`, `inventory`, `relationships`, `rankings`, `sect`, `provinces`, `wiki`, `codex`, `quests`, `news`, `beasts`, `market`, `barter`, `economy`, `character_finder`, `world_legends`. Exact **20-entry browser history** (`Alt+Left/Right`, mouse `XButton1/2`, scroll-Y restoration on `refresh()`, opener focus return on close, `{gone: true}` stale view, 100 ms exit fade with ghost-click blocker disabled under `reduced_motion`/Playwright).
  - **`FullScreenHost` (7 full screens):** `abode`, `dao_do`, `tribulation`, `succession`, `refining`, `talismans`, `auction`. Full-bleed rosewood backdrop flush below Z1 (`72 px`), `← Back to map` (hidden on post-death `succession`), `ask_leave()` keep/discard/cancel dirty guard, `cancel_inline()`, right-slot context pill.
  - **Standalone Overlays & Shared Widgets (19 remaining files + Fight):** `centre_window` (Z7 event popup), `places_panel` (Z6b), `god_mode_drawer` (sandbox-only), `observer_journal_window`, `perk_picker_overlay`, `game_menu`, `focus_comparison`, `map_context_menu`, `companion_material_picker`, `text_panel`, `item_card_view`, `build_preflight_strip`, `place_land_plate`, `non_combat_vfx_fx`, plus `fight_screen` (`ui/fight/`).
- **Pure `EscRouter` (`apps/web/src/ui/input/esc-router.ts`):** Verbatim port of `src/ui/hud/esc_router.gd` returning all **14 paths**: `"settings" | "modal" | "tooltip" | "text_blur" | "panel" | "places" | "z7" | "card" | "banner" | "confirm" | "result_card" | "stop" | "exit" | "menu"` (incl. `in_fight -> "settings"`, `tooltip_first` Refining unwind, focus precedence, ranked map fallback).
- **Nested Lockable Tooltips (`ADR-0005`):** Portal at `z-index: 1050` driven by pure `TooltipChain` state machine: hover-lock ring (static bar when `reduced_motion`), click/middle-click/`Q`/`F2` lock, `[[key|word]]` recursive child tips, `BreakdownDto` tables, `avoid_rects` + `TOP_BAR_SAFE_Y = 74 px` + narrow-viewport (`< 1450 px`) `24×28 px` cascade, and `busy` guard refusing live query tips during active ticks.
- **Theme & Scaling:** `[data-theme="rosewood"]` CSS custom properties (`#24150E`, `#1A0F0A`, `#D4AD5A`, colourblind glyphs), `UiScale` floor `1280×720` scaling cleanly above 1080p, `reduced_motion` + 3-flash/s clamp.

### 4.2 Localization (`.po` + Lazy Tier-2 Sidecars) & Windows Vietnamese IME

- **Tier-1 `.po` + Lazy Tier-2 Sidecars (`apps/web/src/l10n/`):** Build-time `.po` compiler preserves `msgctxt`, `msgid_plural`, and float-safe `plural_index` (`nplurals <= 1 -> 0`, else `Math.abs(n) === 1.0 ? 0 : 1`). Lazy 4-locale LRU cache loads `assets/data/l10n/<locale>/<domain>.json` (`en=53`, `vi=53`, `zh_CN=41`) following `loc.gd` Formula F1 6-step fallback + `npc_dialogue_lines` per-entry merge, single-pass `{token}` substitution, and Formula F3 `««...»»` `en_PSEUDO`.
- **Locale Gate (`ADR-0010`):** Strict `0 [MISSING:` & `0` raw `{token}` on `en`/`vi` (`8,574` keys / `53` overlays each); `zh_CN` (`5,012` keys / `41` overlays, `41.5%` untranslated) gated on fallback safety, zero raw `{token}`, CJK font rendering, and zero regression vs. Godot `zh_CN` (Beta allowlist).
- **Windows Unikey/EVKey `WM_CHAR` IME Defense:** Global hotkeys/Esc check `e.isComposing || e.keyCode === 229` and active text inputs; text fields track `compositionstart`/`compositionend` and normalize via `TextNorm.toNfc()` only on commit (never rewriting `input.value` mid-composition). Manual Windows Unikey/EVKey verification in Wave 5.

### 4.3 Imperative Three.js `SceneRenderer` & `ResourceScope` Leak Prevention

- **Strict Imperative Contract (NO R3F; ESLint bans `three` in `src/ui/`):**
  ```ts
  export interface SceneRenderer {
    readonly backend: "webgpu" | "webgl2";
    mount(canvas: HTMLCanvasElement, w: number, h: number, dpr: number): Promise<void>;
    resize(w: number, h: number, dpr: number): void;
    applyFrame(channel: FrameChannel, buf: ArrayBuffer): void;
    render(dtSec: number): void;
    memoryStats(): { geometries: number; textures: number; programs: number };
    dispose(): void;
  }
  export interface FighterVisualSlot {
    mount(side: "A" | "B", dto: FighterVisualDto, scope: ResourceScope): void;
    onCue(cue: FightVisualCue): void;
    dispose(): void;
  }
  ```
  - Pinned Three.js minor (`0.17x` exact pin) `WebGPURenderer` using **WebGL2-compatible TSL subset only** (zero compute shaders; locked `RenderPipeline`), with 1-file `WebGLSceneBackend` (`WebGLRenderer` + GLSL) behind `SceneRenderer`.
  - **`ResourceScope`:** Every GPU geometry/material/texture/renderTarget/listener registers in `ResourceScope`; `dispose()` calls `scope.disposeAll()` + `renderer.renderLists.dispose()` and asserts `geometries === 0 && textures === 0` (Playwright **30-cycle V8 `HeapSnapshot` `RenderObject` delta == `0`**).
  - **Map (`render/map/`):** Far paper + near painted diorama + `705×1` RGBA GPU lens texture (10 lenses, 1 draw call) + instanced silhouettes + `MapDynamicEntityFrame` travelers + pooled HTML/CSS projected labels (zero `troika-three-text`).
  - **Đạo Đồ & 301-Way (`render/dao_do/`):** `8,066` / `44,599` nodes in **3–5 draw calls** (`InstancedMesh` + batched `LineSegments` + baked MSDF/icon atlas + `DaoDoStateBuffer` + quadtree picking + HTML hover labels).
  - **Fight (`render/fight/`):** **P4a (Migration Gate):** portrait-frame `FighterVisualSlot` + full playback/scrub (`1×/2×/4×`) + data-driven TSL glow/ward/tribulation VFX (`668` arts, `57` wards, `23` bosses) + formation editor. **P4b (Post-Cutover):** drops `PaintedLivingFighterSlot` (Style C, 5,420-image batch + D1–D8) & optional Chibi (Style A) into `FighterVisualSlot`.

### 4.4 Full Web Audio 5-Bus Parity (`apps/web/src/audio/`)

- **5-Bus Graph:** `Master` <- `{Music (2 A/B decks + MusicDuckGain), Ambience (2 A/B decks + AmbienceDuckGain), SFX (8 voices + Combat 6-voice sub-bus), UI (4 voices)}` -> `DynamicsCompressorNode` safety limiter -> `destination`.
- **Full Live Parity:** 9 priority-weighted music pools (`menu:100` .. `map_peace_medieval:0`) + 5 ambience pools (`audio_config.json`), bounded LRU `AudioBuffer` caches (`4` music / `64` SFX), click-free `setValueAtTime` + `linearRampToValueAtTime` / `setTargetAtTime` (`>= 15 ms`) fades, idempotent gesture autoplay unlock, full `CombatSfxMixer` (4-layer stems `cast`/`elem`/`impact`/`resonance`, Tier-2/3 hero clips, ward/companion/tribulation cues, `40–60 ms` cooldown, `<= 6` voice priority stealing, `±3%` presentation-only jitter, `1×/2×/4×` delay compression, **scrub-safe instant silence + duck restore**, `-9 dB` / `-2 dB` @ 4× 60/40 ducking envelope), and localized `MusicPlayerWidget`.

---

## 5. Test-First Oracle, Mutation Gate & Wave 0–5 Execution Map

### 5.1 Pre-Freeze Gate, `oracle_deviations.json`, Spikes & Direct Extractors

- **Pre-Freeze Gate:** Obtain signed user rulings on `gameplay-fun-fatigue-quad-audit-2026-12-23.md` items 1–4 + `fight_engine.hpp:3878` `dmg_more` (623 nodes across 189 Ways storing percentage points read as decimal shares; `combat_effects.json:113158` `dmg_more: 20` -> ×21 in `t23_movements_exact.json`). Tag **`oracle-ref-v1`**, stamp `{git_sha, fight_core_dll_sha256, world_core_dll_sha256, assets_data_tree_sha256}` in `v2/parity/oracle_manifest.json`, and seed **`v2/parity/oracle_deviations.json`**:
  ```json
  { "schema_version": 1, "oracle_tag": "oracle-ref-v1", "deviations": [{
      "id": "DEV-001", "oracle_mode": "known_godot_bug_expect_fix",
      "scope": "sim-combat::fight::dmg_more_scale", "affected_vectors": ["combat/t23_movements_exact", "combat/way_dmg_more_623"],
      "godot_behavior": "fight_engine.hpp:3878 reads pct 20 as share 20.0 (x21)",
      "v2_behavior": "normalized to +0.20 (x1.20) or upstream fix pre-tag", "user_signed_date": "PENDING_USER_RULING"
  }] }
  ```
- **Wave 0a — 4 Risk-Killer Spikes:**
  1. **S1 (`desktop-napi`/Steam):** Main-thread `steamworks-rs` 0.13.1 init before `whenReady()`, deliberate panic caught by `catch_unwind` in `extern "C"`, `restart_app_if_necessary`, zero `steam_appid.txt`, Windows `static_vcruntime` + Linux `$ORIGIN` rpath check.
  2. **S2 (`utilityProcess` + `MessagePort` + `bytemuck`):** 10,000 × 32 KiB `FRAME_LAYOUT` roundtrips (`p99 < 0.5 ms`, bit-exact decode, `0` heap leak).
  3. **S3 (Playwright SwiftShader + `WebGPURenderer` Leak Gate):** `--headless=new --enable-unsafe-swiftshader`, 8,066 instanced nodes, 30 mount/unmount cycles (`RenderObject` + `renderer.info.memory` delta == `0`; triggers 1-file `WebGLSceneBackend` switch if upstream leaks).
  4. **S4 (`ts-rs` v12 + WASM JSON + Bounded `rmp-serde`/`lz4_flex`/`ruzstd`):** Identical native/WASM JSON roundtrip + synthetic 1 GiB zip-bomb, depth-2048 msgpack bomb, and `len = 0xFFFF_FFFF` OOM header rejected as `Err(SimError)` in `< 5 ms`.
- **Wave 0b — 5 Direct Headless Extractors (`TTD_DISABLE_DATA_CACHE=1` + Clean `user://`):**
  1. `export_data_summary.py`: All 88 active + 147 `l10n/` (`en=53`, `vi=53`, `zh_CN=41`) + 1 `archive/` JSONs, raw duplicate-key scan, `check_data_refs.py` cross-refs -> `data_summary.json`.
  2. `export_formula_combat_oracle.gd` (+ 62 `tests/parity` fixtures): **3-tier combat gate** — (a) `<= 1e-9` exact deterministic trace (`fixed_order=true` + scripted `Pcg32`), (b) causal delta across all **70** Dao Do effects + **379** trigger-action pairs + **633 `not_run`** skip checks + `extra_elements >= 0.15` + `settle_talismans` + 4-phase `defeat_check`, (c) `±1.5%` Wilson 95% CI + KS test on `t_ms`/HP for full RNG ranking batches.
  3. `export_oracle.gd`: Direct `GameSession`/`GameQuery`/`MoneyLedger` harness covering all **107 UI-dispatched actions** (`map_window_router.gd`) as hermetic single-step transition vectors (`pre_hash -> cmd -> canonical delta + invariants`).
  4. `soak_envelope.json`: All **35 soak pass checks** from `cycle15-reports/` + 1 fresh `AC-OG-25` run (`ratings=on`, `|gap| < 1e-5`, `AC-NA-07` `60` bootstrap / `p5 >= 60` / `max <= 80` / `<= 25%` family, accepting brief `~4,990` dips).
  5. `ui_contract.json`: Structural manifest from `map_screen.gd:2275,2543`, `esc_router.gd`, `map_window_router.gd`, `crawl_ui.gd` (all 23 registered screens + overlays, 14 EscRouter paths, 20-entry WindowHost history, shortcuts, required l10n keys—zero Godot pixel bounds) + targeted Vulkan baseline PNGs from existing `capture_*.gd`.

### 5.2 `oracle_diff.py`, Gate 0.5 20-Bug Mutation Matrix & Holdout Firewall

- **`v2/tools/oracle_diff.py`:** Refuses to run if live tag/DLL/`assets/data` hashes differ from `oracle_manifest.json`; evaluates `sim-cli oracle-eval` with signed `oracle_deviations.json`.
- **Gate 0.5 Mutation Test (20 Real Historical Bugs in Scratch Godot Checkout — Exit: `20/20` Killed; Slips Trigger 1–2 Isolated Track B QA Lanes):**

| # | Injected Mutant (Domain) | Must Fail | # | Injected Mutant (Domain) | Must Fail |
|---:|---|---|---:|---|---|
| 1 | `dmg_more` 100× pct/share flip (`fight_engine.hpp:3878`) | Combat T1/T2 | 11 | Swap `WorldTicker` `S8b_ties` before `S8_3_agency` | Step trace / soak |
| 2 | `extra_elements` conversion threshold `0.15 -> 0.25` | Combat T1/T2 | 12 | `TieTick` 7-pass sort by string vs. numeric `_id_key` | `TieTick` `proptest` |
| 3 | Swap `defeat_check` phase order (refusal vs. lethal) | Combat T1 | 13 | `observer_watched` consumes 1 RNG draw / perturbs hash | `sim_projection_hash` |
| 4 | Invert `settle_talismans` draw order | Combat T1/T2 | 14 | Hash `agent_phase_id` on unstable int slot vs. string ID | Agency determinism |
| 5 | Execute a `not_run: true` Way effect | Combat T2 (`633`) | 15 | Malformed `FrontendBlock` field fails sim load | Persistence fault test |
| 6 | Non-commutative `Breakdown` bucket order | `Breakdown` `proptest` | 16 | Continue-mode succession clears `outliner_pins` | `FrontendBlock` test |
| 7 | Dao Do mastery refund off-by-one | Dao Do vector | 17 | `S11_prune` compacts protected cast / `past_ties` | `soak_envelope` check |
| 8 | 301-Way node prereq check bypassed | Way action vector | 18 | `EscRouter` swaps `text_blur`/`tooltip` in `tooltip_first` | `ui_contract` / Vitest |
| 9 | `MoneyLedger` debits source before invalid target check | Ledger `proptest` | 19 | `Loc::plural_index("en", 1.4)` returns `0` | L10n unit test |
| 10 | Double-count auction escrow in `M` / Mode 4b order swap | Escrow `proptest` | 20 | `SaveStore` accepts `v2` or bypasses `256 MiB` cap | Adversarial fuzz test |

- **Fresh-Seed Holdout Firewall:** At Waves 2, 3, 4, and 5 Gates, the Gate Architect draws fresh seeds (`date_hash + wave_nonce`), runs `oracle-ref-v1` Godot vs. `sim-cli` in an ephemeral scratch directory, and gates on `oracle_diff.py` PASS.

### 5.3 Agent Ops, 471-Suite Manifest, `v2_check.py` & Performance Scorecard

- **12 Cluster Contracts (`v2/parity/<01..12>.md`, `<= 250` lines each):** Drafted in parallel by read-only `helium-high` readers via `python -I tools/qa/gd_index.py` (whole-file reads `> 1,500` LOC banned), signed by 3 Domain Architects (`neon-high`: Core/Combat, World/Events, Session/Bridge/UI).
- **471-Suite Manifest (`v2/parity/coverage_summary.json`):** Auto-generated across all `471` `*_test.gd` suites (including the **22 currently unmapped files**) tagged `oracle:<pack> | ported:<test_id> | glue | dropped:<reason>`. Blind Opus audits ~60 random `glue`/`dropped` rows per gate.
- **Two-Speed `v2/tools/v2_check.py`:**
  - **Fast Inner Loop (`--crate <name>`, `< 15 s`):** Scoped `cargo check/clippy/nextest`, `tsc --noEmit`, LOC caps (`<= 800` soft warn / `<= 1,200` hard fail excl. `#[cfg(test)]`; `1,500` waiver for pure DTO/match/CSS tables), protected-path lock check.
  - **Full Gate (`--ci`):** `--workspace` check/clippy/nextest, `cargo check -p sim-bridge --target wasm32-unknown-unknown --no-default-features`, `ts-rs` diff (`packages/bridge-types/`), `schemars` diff (`v2/schemas/`), `cargo deny`/`audit`, lossless 88-JSON roundtrip, static bans (`sendSync`, `Buffer::from_external`, `#[derive(Tsify)]`, `steam_appid.txt` in `dist/`, `three` in `src/ui/`), `v2/.gdignore` + `.gitattributes`, and `desktop-napi` build/rpath verification.
- **Parallelism, Cargo Pool & Lock Hooks:** **4–6 pooled Cargo targets** (`v2/.targets/slot-{0..5}`, `CARGO_BUILD_JOBS=2`, `sccache` + `lld-link`) for Rust worktrees; up to **8–12 lanes** for archeology & React/CSS window routes. **Serial barriers (1 writer):** `v2/Cargo.toml`/`Cargo.lock`, `v2/pnpm-lock.yaml`, `sim-api`/`sim-bridge` ABI, `v2/parity/**`, `v2/code-map.json`, `v2/schemas/**`, `desktop-napi` builds, uncontended benchmarks/soaks. Pre-commit/CI hook + `.github/CODEOWNERS` locks `sim-oracle-tests/**`, `oracle_diff.py`, `oracle_deviations.json`, `Cargo.toml` lints, `clippy.toml`, and `eslint.config.*`.
- **Qualified Performance Scorecard (vs. Wave 10 Clean Godot Baseline `rebench_w10_clean_800s.json`):** `WorldTicker` mean/p99 `181.5/333.7 ms` -> **`<= 10/20 ms`**; 800s soak `ratings=off <= 2.0 s`, `compact <= 5.0 s`, `full-scale <= 12–15 s` @ `6,000` (vs. `322.1 s`; `2,400` live & `6,000` stress reported separately); Y200 save/load `1,217 ms` -> **`<= 100 ms`**; headless RSS **`<= 300 MiB`**; desktop tree RSS `1,638 MiB` -> **`<= 1,400 MiB`**; locked **`60 FPS`**; fast `cargo nextest` **`<= 15 s`** (vs. `458.4 s`).

### 5.4 Concrete Wave 0–5 Execution Map

| Wave | Rust / Backend Lanes | Client / Infra / QA Lanes | Hard Exit Gate (1 Blind Opus Audit / Gate, `<= 2` Remediation Rounds) |
|---|---|---|---|
| **0a** | Scaffold 13-crate workspace + excluded `desktop-napi` + `v2/.gdignore` + `.gitattributes` + `v2_check.py` | User bug rulings -> tag `oracle-ref-v1` -> seed `oracle_deviations.json`; execute **Spikes S1–S4** | S1–S4 PASS; `wasm32` skeleton builds; `v2_check.py --ci` green |
| **0b** | Lock `sim-oracle-tests` harness & `oracle_diff.py` | Run 5 direct extractors; **20-bug Gate 0.5 mutation test** (+ Track B QA for slips); publish 12 cluster contracts + 471-suite manifest; enable lock hook | `oracle_diff.py` self-baseline clean; `20/20` mutants killed; Blind Opus Gate 0 PASS |
| **1** | `sim-core`, `sim-data` (88 JSONs + `_shard_manifest.json` + `schemars`), `sim-api`, `sim-state` (`WorldDB` + `MoneyLedger`), minimal `sim-session` + `sim-bridge` (`ts-rs` + `FRAME_LAYOUT`), `sim-cli` | Live Electron (`utilityProcess` + `MessagePort` + main Steam actor) + WASM Worker clients executing 1 real typed roundtrip | `data_summary.json` 100% parity; 2-run identical-seed hash across native & `wasm32`; `v2_check.py` `< 15 s`; Blind Opus Gate 1 PASS |
| **2** | Parallel siblings `sim-character` & `sim-dao` (v5 `8,066` + 301-Way `44,599`) -> `sim-combat` (fight, tribulation, `rayon` ranking) | `ui_map_shell` (Three.js map + HUD + outliner + `EscRouter` 14 paths + `ADR-0005` tooltips), `ui_theme_assets`, `ui_l10n` (`en`/`vi` strict, `zh_CN` safe, IME guard), `ui_audio` (full 5-bus + `CombatSfxMixer`) | **3-tier combat parity PASS** (`<= 1e-9` trace, 70 Dao Do + 379 pairs + 633 `not_run`, `±1.5%` Wilson CI + KS); `Breakdown` `proptest`; live map `60 FPS`; fresh-seed holdout + Blind Opus Gate 2a PASS |
| **3** | `sim-world` (705 provinces, economy/auctions, sects, 7-pass `TieTick`, `build_gen`, `rating_bg_compile`), `sim-events` (342/1,112, quests, voice), growing `WorldTicker` (`S0..S11_prune`) | `ui_fight` **P4a** (portrait-frame + playback + TSL glow VFX + `FighterVisualSlot` + formations), `ui_dao_do` (`InstancedMesh` constellation + Way), first ~10 auto-glob React windows | Single-step world/economy/sect/event vectors PASS; `MoneyLedger` escrow/Mode 4b + `TieTick` `proptest`; P4a `60 FPS` + 30-cycle `0` leak delta; fresh-seed holdout + Blind Opus Gate 3 PASS |
| **4** | `sim-session::{agency S8.3, item_card, meta, god_mode, persistence}` (`TTV2` `rmp-serde`+`lz4_flex` + pure-Rust `ruzstd`/`flate2` legacy Godot reader + `BoundedDeserializer`) | Remaining windows (all **23 registered screens + overlays**, `WindowHost` 20-entry history, `FullScreenHost`), `steamworks-rs` Cloud/Overlay/Deck Input, unpacked Electron packaging, prod WASM bundle | **Gate 2 (Zero Mocks):** All **107 UI actions** PASS; **35-check 16-seed 800s soak PASS** (`ratings=off <= 2.0 s`, `compact <= 5.0 s`, `full-scale <= 12–15 s` @ `6,000`, `|gap| < 1e-5`, `AC-OG-25`, `AC-NA-07`); Y200 save/load `<= 100 ms`; headless RSS `<= 300 MiB`; adversarial save fuzz PASS; 471-suite manifest 100% mapped; fresh-seed holdout + Blind Opus Gate 4 PASS |
| **5** | Replace legacy Python/C++ balance tools (`cast_ratings`, `fight_core_py`, site-planner WASM) with `sim-cli` / `v2` WASM | Full L6 Playwright matrix (`23+` screens × `1280×720`/`1920×1080` × `en`/`vi` strict + `zh_CN` Beta, `0` leak delta, 3-flash/s + `reduced_motion`); Windows real-GPU RSS (`<= 1,400 MiB`) + manual **Unikey/EVKey IME**; real Steam Client + 3-browser WASM smoke | User sign-off -> tag `legacy-godot-4.7.1-final` -> cutover (**P4b** living painted fighters drop post-cutover into `FighterVisualSlot` once 5,420-image art batch & D1–D8 rulings land) |
