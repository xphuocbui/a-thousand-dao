# v2 Architecture Blueprint — Independent Architect #4 (Claude Opus 5.6 High)
- **Date:** 2026-12-23 · **Status:** Proposal (blind; no other proposal was read) · **Implementers:** `gemini-helium-xhigh`, Waves 0–5
- **Input:** `rust-electron-v2-migration-plan-2026-12-23.md` ("the plan") plus direct checks of the repo, the crate registries and a scratch build.
- **Evidence tags:** **[V]** = I ran or read it today. **[R]** = version exists in the registry, not compiled here. **[S]** = must be proven by the named Wave 0a spike. Untagged = design decision.

## 0. What the plan gets wrong (fix before Wave 0)
| # | Plan says | Live truth | Consequence here |
|---:|---|---|---|
| C1 | 107 UI actions | **164** router action names **[V]**: 107 in the `_ACT_*` tables **plus 57** `match` arms (`map_window_router.gd:679-853`). Outside the router: 7 `TurnController` verbs (`cultivate, closed_door, retreat_until_ripe, explore, mission, travel, draw_talisman`), and direct `session.run` calls in `map_screen.gd` for `god_mode_op` (**25** ops), `run_story_seed`, `possess_npc`, `replay_spectator_fight`. | The oracle and the `Command` enum are generated from a scanned inventory (§5.2). A 107-action gate would ship 57 untested verbs. |
| C2 | Tick starts at `S0_auctions` | No such step exists **[V]**. **S0 is `GameSession._pass_season`** (`game_session.gd:1548`, ADR-0014 §2a), which includes the end-of-T open-auction resolve. World auctions run as `S7b`, inside `S7_money`. | §2.5 uses the literal `trace_steps` keys. |
| C3 | `steamworks-rs` 0.13.1 | The crate is named **`steamworks`** 0.13.1 **[V]**; `steamworks-rs` is not on crates.io. | Pin fixed. |
| C4 | Bounded `zstd` saves | `zstd` 0.14.6 **fails** on `wasm32-unknown-unknown` here: it needs clang **[V]**. | `lz4_flex` for v2 saves, `ruzstd` decode-only for Godot saves (§2.7). |
| C5 | `linker = "lld-link"` | Not on PATH; the build fails. `linker = "rust-lld"` (toolchain-bundled) builds, links and runs **[V]**. | §1.3. |
| C6 | `slotmap` arenas | IDs are monotonic, never reused, and persisted (`p15659`, `i65879` with 13,998 live items) **[V]**. Slot reuse breaks iteration order and generational keys solve nothing. | **Drop `slotmap`** (§2.2). |
| C7 | One `sim-world` crate | It would absorb ~150k lines of GDScript: `world` 97k, `economy` 26k, `sects` 13k, `build` 8.6k, `relationships` 5.3k **[V]**. 55 directory pairs reference each other both ways **[V]**. | §1.1 splits it and names each inversion. |
| C8 | Pure crates return `SimError` from `sim-api` | Makes every formula crate rebuild when a DTO changes, and `sim-state` has no edge to `sim-api` anyway. | `SimError` lives in `sim-core`; pure crates never see `sim-api`. |
| C9 | `MessagePort` *transfer* of frames | Electron's `MessagePortMain.postMessage` transfer list takes ports only, so buffers are **copied** **[S2]**. | Fine: §3.2 removes the 60 Hz stream that would have made it matter. |
| C10 | 401 `dmg_more` records / 156 Ways | The audit counts **623 nodes / 189 Ways over 7 modifiers**, `damage` being one. | Deviations are keyed to a generated effect-ID list, never to a count. |
| C11 | "35 soak checks" | The number is not in the harness or its reports; one report holds 123 booleans, many of them duplicated views **[V]**. | The extractor freezes a named list and fails on drift (§5.2). |
| C12 | Frontend shares `../assets` with a hash-locked oracle | Editing any JSON during v2 work would invalidate the oracle hash. | The oracle runs from its own **pinned git worktree** (§5.1). |
| C13 | Latest TypeScript | `typescript-eslint` accepts TypeScript `<6.1.0`; latest is 7.1.2 **[V]**. | Pin **6.0.3**. |
| C14 | L10n is a web-app concern | The soak's prose gates call `Loc.render_chronicle` headlessly (`phase4_gate2_soak.gd:3626`) **[V]**. | Tier-2/chronicle rendering is Rust (`sim-text`); only UI strings are TS. |

`ADR-0007` note: 9 keys + 19 `observer_auto_pause` sub-keys is **right** (`parse_frontend_block`, `map_save_coordinator.gd:298`); that file's "8-key" and "15-sub-key" comments are stale.

## 1. Workspace, build and crate DAG
### 1.1 Crates: 16 libraries + 5 edges
**Principle:** a crate boundary must buy either a compiler-enforced rule or a parallel lane. Size target: no crate absorbs more than ~45k source GDScript lines, much of which (`*_fast.gd`, `*_cache*.gd`, `world_sim_backend*`) is Godot/C++ glue that is not ported.

| Layer | Crate | Owns | May depend on (direct) | Boundary buys |
|---:|---|---|---|---|
| 0 | `sim-core` | typed IDs, `OrdMap`, `gmath` (libm), `GodotRng`, FNV keyed streams, `gsort`, `Breakdown`, `TextNorm`, `SimError` | — | One home for determinism |
| 1 | `sim-data` | raw JSON DTOs, shard loader, `DefId<T>` interning, cross-ref validation, `GameData` | core | `schemars`/`serde` compile cost isolated |
| 2 | `sim-model` | plain persisted records (`Person`, `Item`, `Sect`, `Tie`…), no behaviour | data | Pure crates can name `Person` without seeing `WorldDb` |
| 3 | `sim-state` | `WorldDb` tables, indices, `EventLog`, `MoneyLedger`, `geo` (read-only place/province lookups) | model | Money and indices are private here |
| 3 | `sim-text` | Tier-2 overlays, token substitution, `LocaleFormat`, chronicle/quest/biography/prose rendering, `.po` parser | model | Headless prose gates |
| 3 | `sim-character` | `StatSheet`, roots, traits, realms, techniques, items, crafting, beasts | model | **Pure**: cannot name `WorldDb` |
| 4 | `sim-dao` | Đạo Đồ v5, 301-Way, allocators | character | Pure |
| 5 | `sim-combat` | compile, fight, tribulation waves, rating batch kernel | dao | Pure; `parallel` feature |
| 6 | `sim-npc` | `BuildGenerator`, build sheets, rating compile, ties, `TieTick`, families, memories | combat, state | Shared by economy and world |
| 7 | `sim-economy` | market, pavilion, auctions, trade, `WorldMoney` season | npc | 26k-line lane |
| 8 | `sim-world` | worldgen, provinces, travel, abode, projects, sects + politics, demographics, pruning | economy, text | |
| 9 | `sim-story` | event engine, quests, interaction | world | Sibling of agency: parallel lanes |
| 9 | `sim-agency` | S8.3 agency, arcs, milestones, cast life, scripted, evergreen, dynamic ages | world | Sibling of story |
| — | `sim-api` | `Command`, `Reply`, view DTOs, `FrontendBlock`, `FRAME_LAYOUT`; `ts-rs` derives | model | The only ABI-serial crate |
| 10 | `sim-session` | **write side**: `GameSession`, commands, `WorldTicker`, succession, god mode, meta, persistence | story, agency, api | |
| 11 | `sim-host` | **read side + protocol**: `query/*` (takes `&GameSession`), command pump, job slicing, reply encoding | session | ADR-0006 "queries never mutate" becomes a type error |
| edge | `sim-wasm`, `napi-sim`, `sim-cli`, `sim-oracle-tests` | thin shells | host | `wasm-bindgen` never links into Node |
| edge | `napi-steam` | Steam actor only; **zero `sim-*` deps** | — | Rebuilding the sim never touches Steam |

**Why not the plan's 12?** (a) `sim-world` at 150k lines puts every Wave 3 lane in one crate and one rebuild. (b) The plan has nowhere for pure crates to find `Person`; implementers would add `sim-character -> sim-state` and purity would be gone in week one. (c) `sim-bridge` mixed `wasm-bindgen` into a crate `desktop-napi` links. **Why not finer?** Quests, interaction and events share resolvers; splitting them would add only edges.

**Edge allowlist:** Cargo already rejects cycles, so a "topological DAG check" proves nothing. `v2/dag.toml` stores the table above; a crate may depend on **anything in the transitive closure** of its listed edges (so `sim-combat` may name `sim-character` or `sim-model`) and on nothing else. `v2_check.py` tests `cargo metadata` against that closure. It therefore rejects, for example, `sim-dao → sim-state`, `sim-story ↔ sim-agency` and any domain crate → `sim-api`.

**Known inversions.** Today's mutual references are broken only in these ways; anything else needs an architect:

| Godot cycle | Resolution |
|---|---|
| `character` ↔ `dao`, `dao_do`, `items`, `relationships` | `trait StatProvider { fn contribute(&self, &mut SheetBuilder) }` in `sim-character`; callers pass an ordered `&[&dyn StatProvider]` |
| `economy` ↔ `world` (346 refs) | mostly `WorldDB` and place lookups, now `sim-state::{WorldDb, geo}` |
| `sects` ↔ `economy` | treasuries are ledger accounts; sect policy inputs are plain structs |
| `npc_death` touching everything | `sim-world::demise::run` calls each lower crate's `on_death(&mut parts, &DeathCtx)` in one fixed, tested order |
| `events` ↔ `interaction` ↔ `session` | same crate; `session` constants move down to `sim-model` |
| `combat` ↔ `ranking` ↔ `world` | kernel takes compiled fighters only; choosing pairs and writing results happens above |

### 1.2 `v2/Cargo.toml`
Members in the first `[V]` group compile together for `wasm32-unknown-unknown` on `rustc 1.100.1` in my scratch build.
```toml
[workspace]
resolver = "3"
members = ["crates/*", "edge/napi-sim", "edge/napi-steam", "edge/sim-wasm", "edge/sim-cli", "tests/sim-oracle-tests"]
default-members = ["crates/*", "edge/sim-cli"]

[workspace.package]
edition = "2024"
rust-version = "1.100"
publish = false

[workspace.dependencies]
# [V] compiled for wasm32
serde = { version = "=1.0.230", features = ["derive"] }
serde_json = { version = "=1.0.157", features = ["float_roundtrip"] }   # oracle vectors need exact f64
rmp-serde = "=1.3.1"
lz4_flex = { version = "=0.14.2", default-features = false, features = ["std", "safe-encode", "safe-decode", "frame", "checked-decode"] }
ruzstd = "=0.9.1"        # decode-only, legacy TTDB
miniz_oxide = "=0.9.1"   # legacy gzip saves
indexmap = { version = "=2.15.0", features = ["serde"] }
rustc-hash = "=2.1.5"
libm = "=0.2.16"
bytemuck = { version = "=1.25.2", features = ["derive"] }
ts-rs = { version = "=12.0.1", features = ["serde-compat"] }
schemars = "=1.2.3"
sha2 = "=0.11.3"
thiserror = "=2.0.24"
wasm-bindgen = "=0.2.130"
# [V] native only
rayon = "=1.12.0"
# [R] native only, proven by spikes S1/S2
napi = { version = "=3.18.0", default-features = false, features = ["napi8"] }
napi-derive = "=3.9.0"
napi-build = "=2.8.0"
steamworks = "=0.13.1"
# [R] dev only
proptest = "=1.12.0"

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
panic = "unwind"                       # sim-host catches at the command boundary
[profile.release-node]
inherits = "release"
strip = "symbols"
[profile.release-wasm]
inherits = "release"
panic = "abort"                        # a trap kills the Worker; the client restarts it from the last checkpoint
```

**Lint inheritance:** every crate under `crates/` sets `lints.workspace = true`. `forbid` cannot be relaxed locally (E0453 **[V]**) and workspace lints cannot be partly overridden, so `napi-sim`, `napi-steam` and `sim-wasm` do **not** inherit: each carries its own `[lints]` table, the same except `unsafe_code = "deny"`, with a per-block `#[allow]` and a `SAFETY:` comment. `indexing_slicing` stays off globally, because the gates run `-D warnings` and dense tables index constantly; `sim-session::{persistence, legacy}` turn it on with `#![deny(clippy::indexing_slicing)]`.

Banned by `deny.toml` (with `exclude-dev = true`, since `proptest` needs an entropy crate): `zstd*`, `openssl*`, `getrandom`, `rand`, `slotmap`, `tsify*`, `tokio`, `chrono`, and `cc` except under `napi-*`. Banning `cc` catches every C-linked crate; a blanket `*-sys` ban would hit `js-sys`. My scratch tree has none of these on wasm32 **[V]**.

### 1.3 Toolchain and repo files
```toml
# v2/rust-toolchain.toml
[toolchain]
channel = "1.100.1"
components = ["clippy", "rustfmt"]
targets = ["wasm32-unknown-unknown"]
```
```toml
# v2/.cargo/config.toml            [V] rust-lld + crt-static builds, links and runs on this machine
[target.x86_64-pc-windows-msvc]
linker = "rust-lld"
rustflags = ["-C", "target-feature=+crt-static"]
[env]
TS_RS_EXPORT_DIR = { value = "packages/bridge-types/src/generated", relative = true }
TS_RS_LARGE_INT = "number"         # the default, bigint, cannot come out of JSON.parse
```
- **Large integers:** `number` is honest only if every `u64` that can exceed 2^53 (seed, `rng_state`, hashes) uses the string newtype `U64Str`. A test walks all `sim-api` types and rejects a bare `u64`/`i64` field without a `// range:` note.
- **Already installed [V]:** wasm32 target, `cargo-nextest`, `wasm-pack`, `sccache`. Install `cargo-deny` and a `wasm-bindgen-cli` matching `=0.2.130`. Call `wasm-bindgen` directly, so its version is pinned in one place.
- **sccache** needs `CARGO_INCREMENTAL=0`; use it for pooled slots and CI. A single interactive lane is faster with incremental and no sccache.

`v2/clippy.toml`. I compiled violations of `powf, powi, exp, ln, sin, mul_add, sort_unstable_by, IndexMap::swap_remove, fs::read, HashMap, println` and each was reported **[V]**:
```toml
allow-unwrap-in-tests = true
allow-expect-in-tests = true
allow-panic-in-tests = true
disallowed-types = [
  { path = "std::collections::HashMap", reason = "random order; use OrdMap, or FxHashMap for lookup only" },
  { path = "std::collections::HashSet", reason = "same" },
  { path = "std::time::Instant", reason = "wall clock; only edges time things" },
  { path = "std::time::SystemTime", reason = "wall clock" },
]
disallowed-methods = [
  # platform math: use sim_core::gmath. Repeat for powi, exp, exp2, ln, log10, log2, sin, cos, tan, atan2, tanh, mul_add, and f32
  { path = "f64::powf", reason = "gmath::pow" },
  # order: repeat for sort_unstable, sort_unstable_by_key
  { path = "slice::sort_unstable_by", reason = "gsort::* only" },
  # repeat for IndexMap::remove, IndexSet::swap_remove
  { path = "indexmap::IndexMap::swap_remove", reason = "breaks insertion order; shift_remove or Table tombstones" },
  # effects: repeat for fs::write, File::open, thread::spawn, env::var
  { path = "std::fs::read", reason = "edges own I/O" },
]
disallowed-macros = [{ path = "std::println", reason = "use the event sink" }, { path = "std::dbg", reason = "debug" }]
```

Edges carry `#![allow(clippy::disallowed_methods)]` with a reason; `v2_check` rejects that attribute anywhere under `crates/`.
- **`v2/.gdignore`:** empty file, committed before any other v2 file, so Godot never imports v2.
- **`.gitattributes`** (append): `v2/** text eol=lf`, then `v2/**/*.{png,webp,jpg,ogg,wasm,node,bin}` one line each as `-text`. The binary lines must come **after** the text rule.
- **`v2/pnpm-workspace.yaml`:** `packages: ["apps/*", "packages/*"]`, plus a `catalog:` holding every JS version once **[R]**: `typescript 6.0.3`, `react 19.3.1`, `vite 8.4.5`, `vitest 5.1.2`, `three 0.188.0`, `@types/three 0.188.0`, `electron 45.8.2`, `electron-builder 26.18.0`, `@napi-rs/cli 3.13.0`, `@playwright/test 1.66.1`, `zustand 5.1.1`, `@tanstack/react-virtual 3.15.4`, `eslint 10.17.0`. Set `savePrefix: ""`. No React Query: remote state here is one local actor with an epoch counter, and ~150 lines cover it (§4.1).
```text
v2/
├── .gdignore  AGENTS.md  Cargo.toml  Cargo.lock  dag.toml  deny.toml  clippy.toml  rust-toolchain.toml
├── .cargo/config.toml  pnpm-workspace.yaml  code-map.json
├── crates/ (16 libs)   edge/{napi-sim,napi-steam,sim-wasm,sim-cli}   tests/sim-oracle-tests/ (locked)
├── packages/bridge-types/   # generated TS + FRAME_LAYOUT.ts
├── packages/game-client/    # GameClient interface + electron.ts + worker.ts + mock.ts
├── apps/desktop/ (main, preload, sim-process)   apps/web/ (ui, render, audio, l10n, routes)
├── parity/ (contracts, inventories, coverage_summary.json, oracle_deviations.json)
└── schemas/  benchmarks/  tools/{oracle_diff.py, v2_check.py, oracle/*}
```

## 2. Simulation core and persistence
### 2.1 Determinism contract (`sim-core`)
**Promise exactly this:** v2-native and v2-wasm are **bit-identical** to each other, always. v2 against Godot is **≤1e-9 relative** for formulas and traces and *exact for discrete outcomes*. Bit-exact floats against Godot are not promised, because Godot used its platform's `pow`/`exp`/`log` (164 call sites in `src/gameplay` **[V]**) and v2 uses `libm`.

| Hazard | Evidence | Rule |
|---|---|---|
| **Unstable sort** | `sort_custom` is not stable; 343 gameplay call sites; some have no total order, e.g. `cave_abode.gd:1030` sorts on `ruin_season` alone | `gsort::by_total(v, cmp)` uses a stable sort and, in debug builds, asserts that no two elements compare equal. Where ties are possible, the porter ports Godot's introsort (`gsort::godot_introsort`, verified by golden vectors) **or** adds an ID tie-break and logs a deviation. Never decide silently. |
| **Erase order** | 215 `.erase(` in `world_db.gd`; `Dictionary` keeps order on erase; overwriting keeps position; erase + re-put moves to the end | `Table` tombstones (§2.2); `OrdMap` wraps `IndexMap` and exposes only `shift_remove` |
| **RNG** | Godot `RandomPCG`: f32 `randf` from two draws with a zero early-out (`pcg32.hpp`), bounded-rejection `randi_range`, f32-precision `randf_range`, `randfn` | `GodotRng` ports each method against 10k-draw golden vectors from Godot, including `state` after each call. `seed` and `state` round-trip as decimal strings, as saves do today. |
| **Keyed streams** | `RngUtils.stable_hash` = 32-bit FNV-1a over UTF-8, 80+ seeded sites | `keyed_rng(format_args!)`; the key *format string* is part of the contract. The scanner exports all of them to `parity/rng_keys.json`. |
| **f32 storage** | 46 `PackedFloat32Array` lines; canonical item floats | A field that is f32 in Godot is `f32` in `sim-model` |
| **Number typing** | Godot JSON yields floats; `int(x)` truncates; `roundf` is half-away-from-zero | `gmath::{to_int, roundf, posmod}`; no bare `as i64` on floats |
| **Process hashes** | `.hash()` in ranking/auction code builds cache keys (e.g. `season_batch.gd:311` mixes in an instance ID) | Not ported. If one turns out to affect results, stop and escalate. |
| **Parallel floats** | rayon reduction order varies | rayon only for `map → collect`; folds are sequential, in pair-ID order |

`sim-core::gmath` also has a CI test hashing 1M evaluations on native and wasm.

### 2.2 `WorldDb`: typed tables, not SlotMap
I counted key shapes in a real Y1400 save **[V]**: `people`, `items`, `events`, `ties`, `places`, `sects`, `provinces`, `auctions` all use `prefix + number`, and `people` order is monotonic by ID. Others use derived keys: `standing` is `s#:p#`, `ratings` is keyed by person, `money` has `pool:s#` and `stash:ruin:…`, `event_flags` has `flag:p#|…`, `great_projects` is keyed by place, `world` holds 15 singletons.
```rust
pub struct Table<K: NumId, R> {      // people, items, events, ties, places, regions, sects, provinces, auctions, followups
    rows: Vec<Option<R>>,            // insertion order; None = tombstone
    keys: Vec<K>,
    slot_of: Vec<u32>,               // indexed by numeric id; u32::MAX = absent
    live: u32, next_id: u32,         // next_id persisted; ids are never reused
}
pub struct WorldDb {
    pub people: People, pub items: Items, pub sects: Sects, pub places: Table<PlaceId, Place>, /* … 22 tables */
    pub standing: OrdMap<(SectId, PersonId), Standing>,
    pub flags: OrdMap<FlagKey, Flag>,            // enum key: Person(PersonId, Sym) | World(Sym) | …
    pub singletons: Singletons,                  // clock, wars, meta, arcs, observer_state… as named typed fields
    pub ledger: MoneyLedger, pub log: EventLog,
}
```
- **Get/insert/remove O(1); iteration in insertion order; compaction only in S11 and before save**, preserving order. Port `put` exactly: it replaces in place, and re-inserting an erased key appends. 66k `u32` slots cost 264 KB.
- **IDs:** `PersonId(NonZeroU32)` *is* the number in `p123`. `Display`/`FromStr` give the canonical string, so no save-time string table is needed for entity IDs. Only `DefId<T>` needs one.
- **Indices:** `world_db.gd` carries ~40 lazy caches with version counters, and stale caches are its commonest bug family (§5.3). v2 keeps six eager indices, private to the wrapper types: `items.by_owner`, `items.by_named`, `ties.by_person`, `ties.pair`, `people.living`, `people.by_clan`. Fields that feed an index are private with a setter (`items.set_owner(id, owner)`), so staleness cannot be written. A seventh index needs a benchmark.
- **Rebuild check:** `WorldDb::audit()` rebuilds every index from rows and compares. It runs after each season in tests and in `sim-cli soak --audit`.

**Borrowing rules, in order of preference:**
1. **Destructure:** `let WorldDb { people, sects, ledger, log, .. } = db;` and pass named parts. Step functions take a small `struct S5Parts<'a> { … }`, never `&mut WorldDb`, unless listed as an orchestrator (`ticker`, `demise`, `god_mode`).
2. **Collect IDs, then loop** when the table being iterated also changes. This matches Godot, which snapshots key arrays.
3. **`MutationBatch`** only for producers that must not see their own writes: rating results, the S8.3 decide phase and `AllocatorPlan`. It is a `Vec<Op>` of a closed enum applied in push order; `apply` returns `Err` on a missing entity. **Not** a universal write path: making all steps deferred would change behaviour wherever a step reads its own writes today.

No `Rc`, `RefCell`, ECS or event bus. ECS archetype order is not insertion order, which would break parity for no gain at 15k people.

### 2.3 `MoneyLedger`
```rust
pub enum Holder { Sect(SectId), Npc(PersonId), Pool(MarketKey), Stash(MarketKey), Player }
impl MoneyLedger {
  pub fn transfer(&mut self, from: Holder, to: Holder, want: Stones, cause: Cause) -> Stones; // moved ≤ held; whole stones if Player
  pub fn mint(&mut self, to: Holder, amt: Stones, cause: Cause) -> Stones;
  pub fn burn(&mut self, from: Holder, amt: Stones, cause: Cause) -> Stones;
  pub fn hold_listing_fee(&mut self, lot: LotKey, payer: PersonId, whole: u32) -> Result<()>;  // off-ledger deposit
  pub fn release_listing_fee(&mut self, lot: LotKey) -> Result<u32>;                           // exactly once per lot
  pub fn season_gap(&self) -> f64;
}
```
- **Balances live only here**, as `Vec<f64>` by ID. `Person` has no `linh_thach` field, so an unaccounted purse write cannot compile. This is the main reason `sim-state` is its own crate.
- `Stones` is a newtype without `Add`/`Sub` outside this module. `Cause` is an enum, so a typo cannot split the books.
- **Books:** `gap = ΔM − (minted − burned − player_net)`, where `M` is every holder except the player (`money_ledger.gd:501,662` **[V]**).
- **Off-ledger auction escrow is narrower than the name suggests [V]:** it is only the player-side `reserved_listing_fee` (2% of appraisal), taken straight off `c.linh_thach` (`market_auctions_clearing.gd:426 ff.`). The player is outside `M`, so holding it never moves the gap. v2 keeps held fees as a map *beside* `M` with its own invariant, `Σ held = Σ deposited − Σ released`. The fee for lot *i* is released immediately **after** lot *i*'s bidding closes and **before** its sold/unsold transfer, never in bulk at auction start (`market.md:557`). *Watch:* `refund_person_deposit` can credit a **non-player** record after a detach, which does move `M` without a book entry; capture that case as a vector before choosing the v2 behaviour.
- Deposit, per-lot release, mercy/detach cleanup and Mode 4b ordering form one proptest state machine.
- Summation order equals table order, because `|gap| < 1e-5` depends on it.
- Death, possession, detach and heir promotion go through `ledger.migrate_player(from, to)`. A real 231.91-stone leak came from doing this by hand (`64b8fa496`).

### 2.4 Pure domain crates
- **`sim-character`:** `StatSheet::build(&CharacterView, &[&dyn StatProvider]) -> Sheet`. `Breakdown { label_key, total, steps }` carries l10n **keys**, never text. Proptest: provider order never changes totals. Crafting returns `CraftPlan { costs, rolls, outputs }`; the session applies it.
- **`sim-dao`:** each graph is an immutable CSR (`offsets`, `neighbours`, `node_def`) built once into `Arc<GameData>`. Load asserts **8,066 / 8,933 / 70** and **44,599 / 60,251 / 301**, plus the stored `map_sha256`. An allocation is a fixed bitset (1,009 bytes for Đạo Đồ) beside an ordered `Vec<NodeIx>` of purchase order. `allocate(plan) -> Result<AllocatorPlan, Refusal>` is one function for player preview, player commit and NPCs. **Persist node string IDs**, never `NodeIx`.
- **`sim-combat`:** port from `native/fight_core/src/*.hpp`, **not** GDScript: it is the shipped engine and has no Godot dependency.
```rust
pub fn compile(b: &BuildInput, gd: &GameData) -> Result<CompiledFighter, CompileError>;
pub fn fight<R: Rolls, L: TraceSink>(a: &CompiledFighter, b: &CompiledFighter, o: &FightOpts, r: &mut R, log: &mut L) -> Outcome;
```

`Rolls` is `GodotRng` or a scripted sequence (mirroring `FC_PROBE_ENABLED`). `TraceSink` is `Rows` or the zero-cost `NoTrace`, so ranking and playback are one monomorphised engine (ADR-0001/0015). Effects compile to a flat `Vec<Op>` with an exhaustive `match`; **an unknown trigger or action is a load error**, and the 633 `not_run` effects compile to an explicit `Inert(reason)` that the UI can label. `compile` rejects share-type modifiers with `|v| > 1` unless flagged, so the Way 100× bug class cannot recur. `extra_elements >= 0.15`, `settle_talismans` draw order and the four `defeat_check` phases each get a named test.

**Three-tier gate:**

| Tier | Method | Pass |
|---|---|---|
| A exact | `fixed_order=true` + scripted rolls | discrete fields equal; floats ≤1e-9 relative; same row count |
| B causal | each effect on/off against the same rolls: 70 Đạo Đồ effects, 379 trigger-action pairs, 633 skips | same Δ sign, rows and magnitude (≤1e-9) |
| C statistical | full RNG, ≥20k fights per stratum | win rate within ±1.5 pp with Wilson 95% CI; KS on `t_ms` and end HP, p > 0.01 after Holm correction |

**Key leverage:** the C++ core already has a Python C ABI (`bin/windows/fight_core_py.dll`). `tools/oracle/fight_fuzz.py` drives it and `sim-cli fight --jsonl` on the same random builds and seeds, so Tier A runs on **unlimited** fights with no Godot start-up. Because both sides use the same PCG, most "Tier C" fights should also match exactly. Investigate any that do not before reaching for statistics.

**rayon:** feature `parallel` on `sim-combat` only, off by default, enabled by `napi-sim` and `sim-cli`. `rate_batch(jobs) -> Vec<Outcome>` is identical with it on or off (tested). Batches hold immutable compiled fighters and results land one season late in pair-ID order, exactly as `_roll_ratings()` does. That lag is *behaviour*, not an optimisation, so keep it.

### 2.5 `WorldTicker`
**S0 wraps the tick** (`game_session.gd:1548-1866` **[V]**). *Before:* techniques → rent → cultivation → upkeep → resolve open auctions → **`season += 1`** → talisman exhaustion → natal nourishment → expire event flags → yearly and season-start hooks → apply ratings T−1. *Then* `WorldTicker::tick`. *After:* reconcile player sect/widow state → companions (13b) → quests → rebuild `StatSheet` → old-age check, with the next ratings batch started at the end. Observer mode has a **separate** path, `_pass_world_only_season` (`:15440` ff.), which must never call `_yearly()` or player hooks: port it as its own function with its own vectors.

Tick order, from the `trace_steps` keys (names inside `{}` are profile keys or named calls) **[V]**:

`S1 → S2_spring → S2_people → S3_sects → S4_admission → S4b_beasts → S5_duels → S6_map_prod → S6_provinces → S6_abode → S6_beasts → S6_map_change → S7_economy → S7_money{S7a_money, S7b_auctions} → S8_interact_events{claims prepass, interaction, event_engine, scripted, cast_life, living_era, evergreen, marriages (spring, year>1200), S8_3_agency, S8_natal_sync} → S8b_ties → S9_traits → S10_news → S10b_dynamic_ages → S11_prune`
- `S9_traits` and `S10_news` are **empty markers** today. Keep the enum variants and do not invent work for them. `S10b` has a profile key but no trace key.
- `S11_prune` is staggered: spring compacts the dead and prunes events, summer collects items and expired event state, autumn trims living-NPC clutter, winter slims dead cast and prunes auctions.
- Order is `const ORDER: [Step; N]`; the runner is `for s in ORDER { run_step(s, &mut parts, &mut ctx)? }`. **`TickCtx`** replaces the locals that leak across GDScript steps (`news`, `s8_events`, `heads_by_region`, `sect_realm_counts`, `s4_born`, `last_war_deaths`, `actor_claims`), each documented with writer and readers.
- **Resumable at step boundaries**: this is what makes step replay (§5.2) and job slicing (§3.3) possible.
- `S8_3_agency` draws nothing from `session.rng` (ADR-0017), so its entry point takes no RNG. Its crate-mates `scripted` and `cast_life` **do** take it (`world_ticker.gd`, S8), as does the event engine: call order is part of the contract.
- Performance: the plan's ≤10 ms mean is a target without evidence yet. Gate it as a ratchet from Wave 3 rather than redesigning the data layout on speculation.

### 2.6 Data loading (`sim-data`)
- Input is `trait AssetSource { fn read(&self, path) -> Result<Cow<[u8]>> }`: directory, pack or fetched bytes. `base_dir` then optional `override_dir`, whole-file replacement only.
- Shards follow `docs/data-sharding-plan.md`: `_shard_manifest.json`, `_meta.json`, ordered `shards[]`, merge kinds `scalar`/`concat_list(unique_key)`/`merge_dict`. **Monolith and shard folder both present is an error**; subfolders without a manifest are ignored. Duplicate JSON keys are rejected by a custom map visitor, since `serde_json` keeps the last one silently.
- `RawX` (serde + schemars, `deny_unknown_fields`; `_doc*` keys modelled explicitly) → `X` (interned, validated). `DefId<T>(u32, PhantomData)` implements **neither** `Serialize` nor `Deserialize`, so it cannot reach disk by accident.
- Ship a prebuilt `data.pack` later only if cold parse exceeds 400 ms. Do not build it in Wave 1.

### 2.7 Persistence
**Codec, measured on a real Y1400 Godot save** (16.38 MB raw `TKV2` payload; codec time only, serialisation excluded; one run) **[V]**:

| Codec | Size | Encode | Decode | wasm32 |
|---|---:|---:|---:|---|
| Godot zstd (existing file) | 5.07 MB | — | 56 ms (`ruzstd`) | needs C |
| `ruzstd` fastest | 7.32 MB | 174 ms | — | yes |
| `miniz_oxide` L1 / L6 | 7.04 / 5.47 MB | 73 / 425 ms | — | yes |
| **`lz4_flex` frame** | **8.06 MB** | **28 ms** | **16 ms** | yes |

**Decision: LZ4 everywhere.** It alone leaves room for serialisation inside the 100 ms budget, and it keeps one byte format on desktop, web and Steam Cloud. Cost: files ~3 MB larger than today. The header has a codec byte, so this can change later without a format break. *Rejected:* native-zstd/web-something-else, because cloud saves would not open in the browser build.
```text
"TTD2" | u16 format | u8 codec | u8 section_count | sections: { u8 tag, u32 raw_len, u32 stored_len, [u8;32] sha256(stored) } | bodies
META (uncompressed: slot card, versions, cheated) · SIM · FRONTEND · META_PROFILE is a separate file
```
- **SIM** = `rmp-serde` **named** maps of `SaveV1` mirror structs, not live structs. Every `DefId` becomes a `u32` into a save-local `Vec<String>` table. Unknown content → `SimError::UnknownDef { path, id }` with a per-type policy: drop, substitute or refuse.
- **FRONTEND** is its own section with its own hash. A corrupt or missing block yields per-field defaults and never blocks SIM. Port `parse_frontend_block` field by field, including the `map_lens` → `observer_map_lens` alias, `quiet` forcing three triggers off, and the transient `has_pins` (never saved). Continue-mode clears exactly `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`.
- **Bounds, checked before allocating:** file ≤64 MiB, declared raw ≤256 MiB, `Read::take(raw_len + 1)`, depth ≤1024 (`set_max_depth`), per-table row caps. The hash is verified before decompression.
- **The sim never touches a filesystem.** `sim-session` returns bytes. `napi-sim` does temp → fsync → rename → keep `.bak`; `sim-wasm` hands bytes to the Worker, which writes OPFS. Autosave encodes from a clone taken between seasons.
- **Godot save reader** (`sim-session::legacy`): real files on disk today are **gzip JSON and TTDB v2** **[V]**, all named `.json`, so sniff magic bytes. *Wave 1:* JSON and gzip JSON (all oracle pre-states use this). *Wave 3:* TTDB v1 (Godot `var_to_bytes`) and v2 (`TKV2`, ported from `world_sim_core.cpp:22109`). `ruzstd` decodes a real one correctly **[V]**.
- **Unmodelled-field report:** in oracle mode the importer records every JSON path it did not consume. People have **139** distinct fields and items **73** **[V]**; "0 unconsumed paths" is a Wave 3 exit gate, and the most reliable detector of forgotten features we have.

## 3. Bridge, Electron, WASM, Steam
### 3.1 DTO pipeline
`ts-rs` in `sim-api` is the only source. All enums are internally tagged with struct variants, `#[serde(tag = "kind", rename_all = "snake_case")]`; no tuple variants, `flatten` or untagged. Optional fields are `Option<T>` with `skip_serializing_if` **and** `#[ts(optional)]`; a round-trip test in both languages covers every type. CI regenerates and fails on a diff. **JSON text over both transports**, one encoder and one set of bytes; `serde-wasm-bindgen` is not used.
```rust
pub struct Request { pub req: u32, pub locale: Locale, pub body: Body }        // Body = Command(..) | View(..) | Control(..)
pub struct Reply   { pub req: u32, pub epoch: u32, pub result: Outcome }       // Outcome = Ok(..) | Refused{reason_key, params} | Failed{code}
pub enum Push { JobProgress{..}, SeasonPassed{..}, AutoPaused{..}, SaveDone{..}, SimFault{..} }
```

**Views, not 276 queries.** The 276 query functions are a Godot-side convenience. Expose one `ViewReq` per screen (the 23 `read_window` kinds, HUD, map, outliner, tooltip, pickers) and ~25 `Preview` requests (refining, talisman, barter, auction, build delta…). `parity/query_map.json` maps each of the 276 to a DTO field or `dropped:<reason>`; the gate is 100% mapped.

### 3.2 Hot frames: there is no 60 Hz stream
The game is turn-based and a fight is fully decided before it is shown: `fight_playback.gd` only replays recorded rows **[V]**. So the renderer gets **one immutable buffer per fight or season** and animates on its own clock. This removes back-pressure, frame drops and all `SharedArrayBuffer` need, and makes scrubbing exact.

| Buffer | `#[repr(C)]` record | When |
|---|---|---|
| `FightTrace` | `FightRow { t_ms:u32, kind:u8, side:u8, slot:u8, flags:u8, sym:u32, v:[f32;6] }` = 36 B + string table | once per fight |
| `MapSnapshot` | `Traveller {person:u32, from:u16, to:u16, t:f32, flags:u32}` = 16 B; `ProvincePaint {owner:u16, value:u16, flags:u32}` × 705 | per season / lens |
| `GraphState` | allocation bitset + reachable bitset | per allocation |
| `Series` | `f32` columns | on demand |

`bytemuck::{Pod, Zeroable}`, no implicit padding, `const _: () = assert!(size_of::<FightRow>() == 36)`. `FRAME_LAYOUT.ts` is generated from `offset_of!`, with a layout hash in every header; the TS reader refuses a mismatch. Verify the f32 values are display-only: exact values stay in JSON.

### 3.3 Desktop process model
```text
main process                      utilityProcess "sim"                    renderer (sandbox, contextIsolation)
  napi-steam (30 Hz pump)           sim-process.js                            React + Three
  windows, app://, packaging        napi-sim → std::thread "sim-actor"        GameClient(port)
  brokers the port once ───────►  MessagePortMain ◄──── request/reply/frame ────► MessagePort
```

**Decision: `utilityProcess`, *and* a `std::thread` inside it.** The plan leaves this open. A thread in the main process would route every reply through the main event loop that pumps Steam, and a stack overflow or OOM in the sim would take the window down. The utility process isolates both. The inner thread keeps its JS loop free to accept `Cancel` during an 800-season run. *Cost:* one more process (measure in S2 against the 1,400 MiB tree budget).
- **Two addons.** `napi-steam` loads only in main, `napi-sim` only in the utility process.
- **Actor:** one `mpsc` inbox, one owner of `GameSession`. Long commands are `Job`s with `step() -> Poll`, one season per step; between steps the actor serves `View` requests and `Cancel`. Godot returned `{}` while busy; v2 returns a consistent view with its `epoch`.
- **Copies:** build `Buffer`s with an explicit copy into V8-owned memory. `Buffer::from_external` and napi's from-`Vec` external path are banned (V8 memory cage). `ipcRenderer.sendSync`, `remote` and `nodeIntegration` are banned by lint.
- **Faults:** `sim-host` wraps each command in `catch_unwind`. On panic it marks the session poisoned, pushes `SimFault`, and reloads the last checkpoint. The main process restarts a dead utility process once, then shows the recovery screen. *Never* continue on a poisoned session.

### 3.4 `GameClient` and WASM
```ts
export interface GameClient {
  command<K extends CommandKind>(kind: K, args: ArgsOf<K>): Promise<CommandResult<K>>;
  view<V extends ViewKind>(req: ViewReq<V>): Promise<Versioned<ViewOf<V>>>;
  buffer<B extends BufferKind>(req: BufferReq<B>): Promise<ArrayBuffer>;
  cancel(): void;
  on<P extends PushKind>(kind: P, fn: (p: PushOf<P>) => void): () => void;
  readonly saves: SaveStore; dispose(): Promise<void>;
}
```
- Implementations: `electron.ts` (port), `worker.ts` (WASM), `mock.ts` (recorded fixtures, component tests only; the Wave 4 gate greps production bundles for it). The first two share one conformance suite.
- **WASM:** single-threaded Worker, same `sim-host`. Between job steps the Worker yields through a `MessageChannel`, so `Cancel` arrives. Real `ArrayBuffer` transfer applies here. No `SharedArrayBuffer`, hence **no COOP/COEP requirement**, so it hosts anywhere. Rating batches run in slices at the live 2,400 budget.
- Assets stream by manifest: `data/*.json` first, Tier-2 text per locale on demand.

### 3.5 Steam and packaging
- **Order in `main.ts`:** `restart_app_if_necessary(APPID)` → exit if true → `Client::init_app` → command-line switches → single-instance lock → `app.whenReady()`. No Steam client → `NullSteam`, and the game still runs.
- Actor on the main thread: `setInterval(33)` → `run_callbacks()` in `catch_unwind`; three panics disable Steam for the session. The callback list is closed: overlay toggled, achievements stored, input device changed.
- **Cloud:** Steam **Auto-Cloud** on `userData/saves/` (config, no code). Before quit: finish the write, reopen, verify the hash, *then* let the process exit. This is the answer to blank uploads under Proton.
- **Overlay:** default off-path; `--in-process-gpu` is a launch-option compatibility toggle, never the default. **[S1]** records what works on NVIDIA/AMD.
- **Deck:** Steam Input through Rust with ~14 named actions (confirm, back, end season, next alert, tooltip, tab ±, zoom ±, pan, menu, codex, map lens, fight speed). `navigator.getGamepads` is not used. Text fields call the floating keyboard. Default display 1280×800.
- **Packaging:** `electron-builder` `dir` target. JS in `app.asar`; `.node`, `.dll`, `.so` unpacked; `assets/**` (~2 GB **[V]**) as loose `extraResources`, so a changed picture is a small depot delta. Carry over the superseded-portrait exclusions already listed in `export_presets.cfg` **[V]**. Fixed `productName`, `appId` and `userData` path. Fuses: `runAsNode` off, `onlyLoadAppFromAsar` on. No `electron-updater` or `steam_appid.txt` in release; `package_check` asserts both. `app://` serves assets with HTTP **range** support, required by streamed music.
- Renderer flags: `disable-renderer-backgrounding`, `backgroundThrottling: false`. CSP: `script-src 'self' 'wasm-unsafe-eval'`.
- Linux: build in CI from Wave 1 (`$ORIGIN` rpath check, glibc 2.17). Shipping native Linux or the Windows build under Proton on Deck is a Wave 5 decision based on measurements.

## 4. Frontend
### 4.1 Routes and state
One file per screen, and no central list to conflict on:
```ts
// apps/web/src/routes/refining.route.tsx
export default defineRoute({ kind: "refining", host: "full", hotkey: null, width: null,
  escScope: "tooltip_first", view: (s) => ({ kind: "refining", subject: s }), component: lazy(() => import("../ui/windows/refining/Refining")) });
// routes/index.ts:  import.meta.glob("./*.route.tsx", { eager: true })  → duplicate kind or hotkey throws at boot
```

`v2_check` compares the globbed kinds with `parity/ui_contract.json`, so a missing screen fails CI. **All 42 files in `src/ui/windows/`** are classified **[V]**:

| Class | Files | v2 form |
|---|---|---|
| Side window (15, `WindowHost`) | character, inventory, relationships, rankings, sect, province, wiki, codex, quests, news, beasts, market, barter, economy, character_finder | `host: "window"` |
| Full screen (6 + `dao_do_screen` from `src/ui/dao_do`) | abode, tribulation, succession, refining, talisman, auction_house | `host: "full"` |
| Overlay / modal (11) | centre (Z7: summary, event card), focus_comparison, game_menu, god_mode_drawer, observer_journal, perk_picker, map_context_menu, companion_material_picker, places_panel, text_panel, world_legends | `host: "overlay"` + `layer` |
| Host (3) | window_host, full_screen_host, game_window | `ui/shell/` |
| Helper (7) | build_preflight_strip, illustrated, item_card_view, non_combat_vfx_fx, place_land_plate, wiki_data, window_ui_helpers | `ui/components/` |

- **State:** `useView(req)` = `useSyncExternalStore` over an LRU keyed `(req, locale, epoch)`; a new epoch refetches mounted views and shows the old value meanwhile. Zustand holds *only* `FrontendBlock`, window history and settings. No sim value is ever copied into a store.
- **Rules by lint:** `ui/` cannot import `three` or `render/`; `render/` cannot import `react`; nobody imports `packages/game-client/src/*` internals. Lists over 100 rows are virtualised.
- **Rosewood theme:** all colours, spacing and fonts are CSS custom properties under `[data-theme="rosewood"]`; a raw hex in a component fails stylelint. UI scale follows today's `ui_scale.gd` rule.

### 4.2 Shell state machines (pure TS, no DOM)
- **`pickEsc(s): EscAction`** ports `src/ui/hud/esc_router.gd` line for line, including the `tooltip_first` workbench branch. The 14 results are `settings, modal, tooltip, text_blur, panel, places, z7, card, banner, confirm, result_card, stop, exit, menu`. The oracle dumps the **complete truth table**: 13 booleans × 5 focus values = 40,960 rows, one byte each. This is a proof, not a sample.
- **`windowHistory` reducer:** 20 entries (`ui_windows.json history_max`), open-after-back drops forward entries, same kind + subject refreshes in place, close returns focus to the opener, `navigating_away` cancels previews.
- **`FullScreenHost`:** replaces everything except the top bar; Esc cancels an armed confirm before leaving.
- **`TooltipChain`** (ADR-0005): port `tooltip_chain.gd` as `(state, event, now) → state` with an injected clock. Depth 5, then the wiki. Locking a level locks those below it. A click outside a locked chain closes it and is swallowed. Q/F2 opens locked with keyboard focus. The view is a portal with `popover="manual"`; words are `<button data-tip>`, so screen readers reach them. `Breakdown` DTOs render as tables.
- Layers are one enum `Layer = map < hud < window < full < centre < drawer < modal < tooltip < toast`. No numeric `z-index` elsewhere.

### 4.3 Localisation and Vietnamese input
- **Tier 1 (UI strings):** `assets/l10n/ui/{en,vi,zh_CN}.po` stay the source: 8,574 `en` IDs, 19 contexts, 6 plurals **[V]**. `sim-cli l10n-pack` compiles them to JSON per locale; `t(key, params, ctx)` and `tn()` are synchronous. Keys are a generated string-literal union, so a missing key is a type error.
- **Tier 2 (content overlays, ~12 MB per locale [V]):** loaded lazily, per domain, by **Rust** `sim-text`. Views arrive already localised for `Request.locale`. The renderer never holds these files, and switching locale is a refetch. Chronicle, quest and biography rendering have one implementation, tested headlessly.
- **Fallback:** requested → `en` → `[MISSING:key]`. `en` and `vi`: zero `[MISSING:` and zero raw `{token}`. `zh_CN` is Beta: zero raw tokens, no crash, CJK glyphs present, missing count ≤ the frozen baseline. Port `en_PSEUDO` for overflow tests.
- **`TextNorm`:** fold/search in Rust; TS gets a small copy for instant list filtering, both tested on one golden file (`đ/Đ`, stacked tones, NFD input).
- **Unikey/EVKey** normally send **backspace + replacement characters**, not composition events, so guarding on `isComposing` alone is not enough:
  1. Text inputs are **uncontrolled** (`defaultValue` + ref). Never write `value` back, trim, normalise or re-key while focused.
  2. Normalise to NFC only on commit (blur/Enter); filtering is debounced 120 ms on a copy.
  3. The global hotkey router ignores every key while an editable element has focus, except Esc and Ctrl/Alt chords. Skip when `isComposing || keyCode === 229`. Esc during composition belongs to the IME.
  4. No `maxLength` attribute; enforce length on commit.
  5. Playwright replays recorded key sequences for "Đạo Đồ", "Nguyễn", "tông môn" in both modes. A manual Windows check with real Unikey **and** EVKey runs in **Wave 2**, not Wave 5: finding it late means rewriting every input.

### 4.4 Three.js
- **One renderer, one canvas, for the life of the app.** Known `WebGPURenderer` leaks hit create/destroy cycles, so do not create and destroy. Screens are `SceneModule`s; the canvas element is re-parented.
```ts
interface SceneModule<P> { mount(ctx: RenderCtx, scope: ResourceScope): void; update(p: P): void; frame(dt: number, now: number): void; pick(x: number, y: number): Pick | null; }
```
- **`ResourceScope`:** every geometry, material, texture, target, listener and observer is created through `scope.own(x)`; unmount disposes in reverse order. Lint bans `new THREE.*Geometry|*Material|*Texture` outside `scope.own(...)`. In dev, a `FinalizationRegistry` warns about dropped scopes.
- **Fallback, stated honestly:** TSL materials do not run on `WebGLRenderer`. The ladder is (1) WebGPU; (2) the same `WebGPURenderer` with `forceWebGL: true`, same TSL; (3) only if **[S3]** fails, `WebGLRenderer`. To keep (3) at one file, scenes may request only ~12 **named** materials from `render/materials.ts` (`mapBase, provinceTint, borders, sprite, glow, ribbon, node, edge, paper, ward, slash, flash`); `materials.glsl.ts` would implement those names. Build it only if S3 fails; never carry both. No compute, storage buffers or timestamp queries.
- Render **on demand**: idle map and Đạo Đồ draw zero frames.

| Scene | Technique |
|---|---|
| **Map** | Tiled paper/relief textures by zoom with an LRU; province lens = ID texture + 705-entry palette, so changing lens uploads 3 KB; instanced travellers and symbols; borders from the ID texture in the shader; labels are ≤150 pooled DOM nodes with collision culling |
| **Đạo Đồ / Way** | One `InstancedMesh` for 8,066 nodes on an atlas; one instanced ribbon mesh for 8,933 edges; state in a data texture; CPU grid-hash picking (no raycaster); labels in DOM for hovered, notable and searched nodes only. Ways reuse the same module with another graph |
| **Fight P4a (gate)** | Portrait-frame fighters, full playback, log, ward/slash/glow VFX driven by `vfx_recipes.json` |
| **Fight P4b (after cutover)** | Living painted fighters |

- **`FighterSlot`** is the P4a/P4b seam: `interface FighterSlot { load(sheet: FighterLook): Promise<void>; pose(p: Pose, t01: number): void; anchor(n: "head"|"hand"|"chest"|"feet"): Vec2; dispose(): void }`. P4a's `PortraitSlot` maps poses to frame motion. VFX attach only to anchors, so P4b changes one file. Style C is the default and chibi is an option (user decision 2026-12-19); it stays one fighter against one, with no positions.
- Playback is a pure function of `(trace, t)`: scrubbing anywhere, at any speed, gives the same picture. At most 3 flashes per second is enforced in the `flash` material's scheduler, not per effect. `reduced_motion` swaps shakes and streaks for fades.

### 4.5 Web Audio
```text
music deck A/B (<audio> → MediaElementSource) ─► Music ┐
ambience deck A/B ─────────────────────────────► Ambience ┤► Master ► limiter (−1 dB) ► out
8 SFX voices · 6 combat voices ► compressor(−14 dB, 2.5:1, 8 ms/160 ms) ► SFX ┤
4 UI voices ───────────────────────────────────► UI ┘
```
- Compressor and limiter values come from `default_bus_layout.tres` **[V]**.
- **Music and ambience are streamed, not decoded.** A 3-minute stereo track decoded at 48 kHz float is ~69 MB; the plan's LRU of `AudioBuffer`s for music would dominate the memory budget. Short SFX use an LRU of decoded buffers capped at 48 MB.
- Port `music_director.gd` as a pure picker: 9 pools with priorities and interrupts, 5 ambience pools, 4–12 s gaps, `default_min_repeat_gap` 5, 2.2 s fades, 0.9 s interrupts. Randomness is cosmetic, seeded in TS, and never touches sim RNG.
- Gain changes use `cancelAndHoldAtTime` (or a set-value fallback) then `setTargetAtTime`/`linearRampToValueAtTime`; never assign `.value` on a sounding node.
- `CombatSfxMixer`: 4 stem layers, per-cue cooldowns, voice stealing by priority then age; scrubbing, pausing or seeking mutes combat voices within 30 ms. Cues derive from `FightRow`s, so audio and picture cannot drift.
- Autoplay unlock on first pointer or key event; suspend when hidden (web); `MusicPlayerWidget` at parity.

## 5. Oracle, mutation gate and agent operations
### 5.1 Freeze protocol
1. **User rulings** on audit items 1–4 and the Way modifier scale. **Recommendation: fix item 1 in Godot's data before tagging.** Then v2 has nothing to deviate from, and Tier A stays meaningful for the affected Ways.
2. Add one observe-only hook, `step_probe: Callable`, to `WorldTicker.tick`, called after each step with **both** the DB and the step locals that later steps read (everything in `TickCtx`, §2.5: `news`, `s8_events`, `heads_by_region`, `s4_born`, claims, war deaths, the open ledger books). A DB snapshot alone cannot start step k. Prove it inert **while actually dumping**, because `to_dict` flushes deferred purse/age caches mid-tick: `sim_projection_hash` and `rng_state` must equal the unhooked build for seeds 11/23/37 over 40 seasons, ratings off and on. If flushing changes anything, dump from a copy.
3. Tag `oracle-ref-v1`. `git worktree add ../my-game-oracle oracle-ref-v1`, then `python -I tools/dev/setup_worktree.py` inside it (the DLLs are untracked and must be copied; it also isolates `user://`). **All** oracle runs use this tree, its DLLs and its `assets/data`. v2 parity runs pass `--data-dir ../my-game-oracle/assets/data`. The main tree stays free to move.
4. `parity/oracle.lock.json`: commit, Godot binary hash, DLL hashes, `assets/data` tree hash. `oracle_diff.py` refuses on a mismatch and always sets `TTD_DISABLE_DATA_CACHE=1` with a fresh `user://`. This matters: `active.md` records a cold-versus-warm cache divergence on seed 11.

### 5.2 Wave 0a spikes, Wave 0b extractors
| Spike | Proves | Pass |
|---|---|---|
| **S1 Steam** | `napi-steam` in Electron main: init before ready, pump, `catch_unwind`, overlay flags, Null fallback | 10 min clean; forced callback panic survives |
| **S2 Transport** | utilityProcess + port + actor thread; copy semantics; crash restart | 10k × 64 KB round trips; p99 ≤4 ms; zero main-thread stalls >16 ms; killed process recovers |
| **S3 Render** | one persistent renderer; WebGPU and `forceWebGL`; SwiftShader in Playwright | 30 mounts of a 8k-instance scene: Δgeometries = Δtextures = 0; heap slope ≤1% |
| **S4 Types + save** | `ts-rs` + JSON in both hosts; bounded msgpack; LZ4 on wasm; native/wasm hash equality for `gmath`, RNG, sort | round trips equal; five malformed inputs return `Err` |

Every **[R]** pin is confirmed or replaced here, then locked.

| Extractor | Output and method | Fails when |
|---|---|---|
| `scan_inventory.py` | `actions.json` (router ∪ turn verbs ∪ god ops ∪ direct `session.run` sites), `queries.json`, `rng_keys.json`, `routes.json`. Static parse. | counts differ from the lock, or a dispatch site cannot be classified |
| `export_data_summary.py` | per-file counts, key sets, duplicate keys, cross-refs through `check_data_refs.py`, canonical SHA per file | any duplicate key |
| `export_rng_golden.gd` | 10k draws per method + state; sort vectors with ties; `TextNorm`; number formatting | — |
| `export_formula_combat_oracle.gd` | extends the 62 `tests/parity` fixtures: compile output, Tier A traces, Tier B pairs | a trigger-action pair has no vector |
| `export_oracle.gd` | per action ≥3 vectors (success, refusal, boundary) from 12 named pre-saves: `{pre_ref, cmd, result, db_delta, rng_after, ledger_gap}` | an inventory action has no vector or signed waiver |
| `export_steps.gd` | **step replay**: through `step_probe`, `db_delta`, the `TickCtx` dump and `rng_state` after every tick step, 6 seeds × 12 seasons (incl. all four S11 seasons, a war, a spring marriage) | — |
| `export_esc_table.gd` | the 40,960-row Esc table; tooltip and window-history scripts | — |
| `soak_envelope.py` | named checks from `cycle15-reports/*.json`: explicit path list, bands from ≥8 seeds, ledger 1e-5 | a listed path vanishes, or the list ≠ the signed count |
| `ui_contract.py` | routes, controls, string keys, shortcuts, layers. **No Godot layout bounds** | — |

**Step replay is the core idea.** World RNG makes a long run chaotic: one flipped branch and everything after differs, so "logical parity" becomes a matter of opinion. Instead, load Godot's DB **and `TickCtx`** from *before* step k, run only step k in Rust, and compare. Divergence cannot accumulate, a failure names one step and one record, and lanes can port steps in any order. **`rng_state` after the step is the cheapest strong signal:** if it matches, every branch that consumed a draw went the same way. Allowed mismatches are only those where `oracle_diff` shows the deciding comparison was within 1e-9 ("near-tie"), budgeted at ≤1 record per 10,000. Whole-run statistics (the soak envelope) then test only what they are good at.

`oracle_diff.py`: canonical JSON (sorted keys, shortest round-trip floats, IDs as strings), ordered compare where order is behaviour (news, event queue, table order), per-path tolerances from `tolerances.toml` (locked), first-divergence report ≤40 lines. Exit codes: 0 same, 1 differs, 2 oracle stale, 3 harness error; **2 and 3 are never reported as pass**.

**`oracle_deviations.json`:** seeded entry (only if the user freezes the bug unfixed):
```json
{ "id": "DEV-001", "title": "Way percent-vs-share modifier scale (100x)", "status": "awaiting_user_ruling",
  "mode": "known_godot_bug_expect_fix", "godot_ref": "native/fight_core/src/fight_engine.hpp:3878",
  "scope": { "effect_ids_file": "deviations/DEV-001.effects.json", "generated_by": "tools/oracle/enumerate_way_scale.py",
             "modifiers": ["damage","linh_luc_regen","health_regen","ward_bypass","element_stack_strength","basic_attacks","shield_capacity"] },
  "expect": { "rule": "v2 value = godot value / 100 for listed ids only", "packs": ["combat.tier_a", "combat.tier_b"] },
  "signed_by": null, "signed_at": null }
```

Each deviation states what v2 *should* produce and is asserted, so it is a test and not a hole. An unsigned or unmatched entry fails the gate. The enumeration must reconcile the plan's 401/156 with the audit's 623/189.

### 5.3 Gate 0.5: mutation test
Twenty patches applied one at a time to a scratch checkout of the oracle, running only the listed pack. Drawn from bugs this repo really fixed, or from ADR invariants (†).

| # | Re-injected bug | Must go red in |
|---:|---|---|
| 1 | Heir promotion bypasses the ledger (−231.91 stones, `64b8fa496`) | action `succeed_heir` gap |
| 2 | Kiln-fee pre-check missing on one refining op (`64b8fa496`) | action refusal vector |
| 3 | Follow-up event fires for a dead NPC (`64b8fa496`) | step S8 |
| 4 | Auction settle skips the reserve-floor re-check (`64b8fa496`) | step S7 |
| 5 | Conquest drops loyalist drift (`64b8fa496`) | step S3 |
| 6 | Overdue loan not written off on death (`64b8fa496`) | step S2_people |
| 7 | `art_tag_grant`/`root_lacks` mismatch in preflight (`64b8fa496`) | view `build_preflight` |
| 8 | Sealing-job view served from stale cache (`64b8fa496`) | action → view vector |
| 9 | Sworn siblings can kill each other in arc duels (`1fc51d585`) | step S8 + soak relationship check |
| 10 | Pending `w_tie_queue` ignored in sworn/master exclusion (`1fc51d585`) | step S8b |
| 11 | Betrayal leaves spouse ties intact (`5e225e476`) | step S8 / S8b |
| 12 | Expired event state pruned in the wrong season (`5e225e476`) | step S11 (summer) |
| 13 | NPC pools stale after an `is_player` flip (`0f41feec5`) | save-reload-continue |
| 14 | Divine checkpoint cache survives rollback (`7923300e9`) | god-mode rollback vector |
| 15 | Tie migration runs without a clock (`9f3762d69`) | save-reload-continue |
| 16 | Market evaluation with null builds skips the Đạo Đồ map (`market_eval.gd:2053`) | step S7 |
| 17 | † Ratings applied the same season instead of T−1 | step S0 |
| 18 | † `extra_elements` threshold 0.15 → 0.20 | combat Tier B |
| 19 | † Talisman settle draws in reversed order | combat Tier A |
| 20 | † Malformed `frontend` block fails the whole load | persistence corruption pack |

Pass = 20/20 red, or a user-signed exception. **A slip means fix the oracle first**; 1–2 targeted QA lanes then look for siblings of the slipped class only. At Gates 2 and 4, five mutants per crate are injected into **Rust**, chosen by the auditor and unknown to the lanes, because a sensitive oracle against Godot does not prove a sensitive harness against v2.

### 5.4 Holdout, locks, suite manifest
- **Fresh seeds:** `seed = SHA256(gate ‖ candidate_commit ‖ user_nonce)`, with the nonce given after the code freeze. The runner works in a temp dir and prints pass/fail plus the failing *step name* only. After a failure the seed is burnt and moves into the public pack.
- **Lock hook** (pre-commit + CI) on `v2/tests/sim-oracle-tests/**`, `v2/tools/oracle*`, `v2/parity/{oracle.lock,tolerances,oracle_deviations}*`, `clippy.toml`, `[workspace.lints]`, `dag.toml`, eslint and stylelint configs: needs a commit trailer `Oracle-Change: <reason>` and a CODEOWNERS review. CI also counts `#[ignore]`, `.skip`, `allow(clippy::disallowed` and tolerance edits against a ratchet.
- **471 suites [V]:** `coverage_summary.json` has one row per `*_test.gd`: `{suite, cases, tag, target, reason, reviewer}` with tag `oracle:<pack> | ported:<test_id> | glue | dropped`. `ported` and `oracle` targets must **exist and run**. Defaults by folder are proposals only; a human or auditor confirms `glue` and `dropped`, 60 random rows per gate. Compute the unmapped list with `validate_code_map.py` instead of trusting "22"; a rough prefix match gave me 89.
- **Ported tests keep the Godot assertion's numbers.** Rewriting an expectation to match Rust output is the one unforgivable move; `AGENTS.md` says so in its first ten lines.

### 5.5 `v2_check.py`
| | Fast (default, changed crates, target ≤15 s warm) | `--ci` |
|---|---|---|
| Rust | `cargo check` + `clippy -D warnings` on touched crates and direct dependents; `nextest` on touched crates | workspace, all features, `wasm32` build, `release-wasm` hash parity, `cargo deny` |
| Structure | `dag.toml`, file size (soft 800, hard 1,200; 1,500 for tables), locks, banned words (`sendSync`, `from_external`, `Tsify`, `SharedArrayBuffer`) | + route/action/query coverage, `ts-rs` + schema diff, 471 manifest |
| TS | `tsc --noEmit`, eslint on changed files | full eslint, vitest, Playwright smoke |
| Data | — | lossless load of every JSON, l10n strictness |

Output: one line per gate and ≤20 lines per failure, so agents can read it. `--json` for tooling. It never edits files.

**Agent operations.** `AGENTS.md` ≤120 lines: DAG table, forbidden list, slot usage, how to run one oracle pack. Before porting, run `python -I tools/qa/gd_index.py outline|slice`; raw reads of files over 1,500 lines are forbidden. Every port PR carries: source symbol list, oracle IDs turned green, deviations (normally none), LOC. Rust lanes: 4–6 slots `v2/.targets/slot-N`, `CARGO_BUILD_JOBS=2`. Single-writer files: `Cargo.toml`/`.lock`, `pnpm-lock.yaml`, `sim-api`, `sim-model`, `dag.toml`, `parity/**` sign-offs. An implementer never edits an oracle pack that judges their own lane.

### 5.6 Wave map
| Wave | Rust lanes | Client lanes | Exit gate |
|---|---|---|---|
| **0a** | `.gdignore`, workspace, `dag.toml`, `v2_check` | S1, S2, S3 | S1–S4 pass; every [R] pin confirmed; rulings recorded; tag + worktree |
| **0b** | extractors (3–4 lanes), 10–12 contracts ≤250 lines | `ui_contract`, baseline PNGs | 164 + 7 + direct actions covered; self-diff clean twice; mutation 20/20; blind audit |
| **1 Spine** | `core`, `data`, `model`, `state`, `api`, minimal `session` + `host`, JSON save import | `game-client` ×2, shell, `defineRoute`, one real screen | RNG/sort/math golden exact; all JSON lossless; one command + one view through Electron **and** WASM; native = wasm hash |
| **2 Mechanics** | `character` · `dao` · `combat` · `text` | map scene · HUD/tooltip/Esc · l10n/IME · audio | combat Tiers A/B/C; ≥1M DLL-fuzz fights; Esc table 100%; **manual Unikey/EVKey pass**; holdout |
| **3 World** | `npc` → `economy` → `world`, steps ported independently through step replay; TTDB reader | Fight P4a · Đạo Đồ/Way · windows batch 1 (10) | S1–S7, S8b, S11 step packs green; ledger + listing-fee proptest; **0 unconsumed save paths**; P4a 30-cycle zero delta |
| **4 Life** | `story` ∥ `agency`, full `session`, god mode, meta, save v2 | remaining windows and overlays · Steam/packaging · production WASM | **no mocks**; every action vector; all steps; 16-seed 800-season envelope; save and load ≤100 ms; hostile-input fuzz; 471/471 mapped; Rust mutants; holdout |
| **5 Qualify** | `sim-cli` replaces balance tools (`cast_ratings`, `fight_core_py`, site WASM) | screens × 2 sizes × `en`/`vi` + `zh_CN` Beta; real-GPU soak; Deck; 3 browsers | user sign-off → `legacy-godot-4.7.1-final` → cutover. P4b follows |

- **Critical path:** `model → state → npc → economy → world → {story ∥ agency} → session`. Freeze `sim-model` record shapes early in Wave 1, generated from the save census rather than discovered lane by lane.
- **Step replay lets Wave 3 start early:** S7 can be ported and proven before S2 exists.
- **Budgets:** ratings at both 2,400 (live) and 6,000 (stress), reported separately. Tick, soak, RSS and save targets are the plan's; from Wave 3 they are ratchets, hard only at Gate 4.

## 6. Where I expect disagreement
The arguments are inline: no `slotmap` (§2.2), 16 crates (§1.1), balances only in the ledger (§2.3), LZ4 everywhere (§2.7), utility process **plus** thread (§3.3), whole traces instead of frame streams (§3.2), one renderer for the app's life (§4.4), content text in Rust (§4.3), streamed music (§4.5), step replay as the main oracle (§5.2). If only one survives the synthesis, keep **step replay**: it is what lets many agents port a chaotic simulation in parallel and still know who broke it.

## 7. Open items
**User rulings needed before the tag:** audit items 1–4 (my advice: fix #1 in data; freeze #2–#4 as they are and improve them after cutover); near-tie budget 1 in 10,000; `zh_CN` Beta wording.

**Not verified by me:** every npm pin and `napi`/`steamworks`/`proptest` beyond registry existence; Electron buffer-copy semantics (S2); the current state of the Three.js leaks (S3); whether `gsort::godot_introsort` can match Godot on every tie (golden vectors decide); all performance targets except the codec table. The 379 trigger-action pairs and the 5,420-image figure are carried over from the plan.

**Largest risk:** not Rust. It is behaviour nobody listed: 139 person fields, 84k lines of session code, 276 queries. The three inventories (actions, unconsumed save paths, query map) exist to make forgetting something fail a gate.
