# v2 Architecture Blueprint: Independent Proposal, Architect #5 (Claude Opus 5.6 High)
- **Date:** 2026-12-23. **Input:** `production/plans/rust-electron-v2-migration-plan-2026-12-23.md` ("the plan") plus read-only checks of the live repo. No other proposal was read.
- **Evidence tags:** **[R]** checked in this repo today. **[S]** proven in a throwaway build outside the repo today (`rustc 1.100.1`). **[W0]** design claim that Wave 0a must prove. Anything untagged is a decision.
## 0. What changes against the plan
### 0.1 Factual corrections (fix these before anyone writes an extractor)
| # | The plan says | The repo says | Consequence |
|---:|---|---|---|
| C1 | 107 UI-dispatched actions | **164** names in `map_window_router.gd::resolve_session_action`: 107 in the 12 `_ACT_*` lists **plus 57 in `match` arms** [R]. Also outside the router: 7 focus verbs in `turn_controller.gd::end_turn`, direct `session.run` calls in `map_screen.gd` (sandbox, possess, detach, story seed, replay), `god_mode_op` with **25 ops**, and event / mercy / perk choices [R] | A 107-action oracle leaves a third of the router untested. The extractor enumerates; nobody types a number |
| C2 | `S0_auctions` is the first `WorldTicker` step | `WorldTicker.tick` starts at `S1`. Auction auto-resolve runs in the **session**, before `season += 1`, in both `_pass_season` and `_pass_world_only_season` [R] | §2.6 defines a session pipeline *around* the ticker |
| C3 | (silent) | `_roll_ratings()` runs before the tick, `_start_ratings()` after it; a batch is applied **one season late** [R] | A game rule, not an optimisation. Keep it even though Rust could finish in-season |
| C4 | `zstd` for saves | C-backed `zstd 0.14.6` **fails to build for wasm32 here**: `failed to find tool "clang"` [S]. Pure-Rust `ruzstd`, `lz4_flex`, `flate2/rust_backend` all build [S] | §2.7: LZ4 frame for v2 saves, `ruzstd` decode-only for Godot saves |
| C5 | `lld-link` for MSVC; install wasm32, nextest, wasm-pack | `lld-link` is not on PATH. **`linker = "rust-lld"` links today** against VS 2022 BuildTools [S]. wasm32, `cargo-nextest`, `wasm-pack` are already installed [R]. Git's `link.exe` shadows MSVC's on PATH [R] | Use `rust-lld`. The only install left is naming toolchain `1.100.1` (today it is installed as `stable`), which rustup downloads once |
| C6 | `slotmap::SlotMap` arenas | IDs are monotonic strings (`p4880`, `e216421`) and tables iterate in insertion order [R]. SlotMap reuses freed slots, so its iteration order is not insertion order | §2.1: dense `Table<Id, T>` |
| C7 | (silent) | 343 `sort_custom` calls in `src/gameplay` [R]. Some comparators are not total (`young.sort_custom(a.age > b.age)`). Many compare `str(id)` (`"p10" < "p2"`), while `tie_tick.gd` uses numeric `_id_key` [R] | Deriving `Ord` on `PersonId(u32)` silently changes game behaviour. §2.2 |
| C8 | Combat trace `<= 1e-9` from the existing fixtures | Existing parity suite tolerance is **1e-6** [R] | The 1e-9 tier needs new full-precision traces. The old fixtures remain a 1e-6 tier |
| C9 | `dmg_more`: 401 records, 156 Ways | The quad audit says **623 nodes, 189 Ways, 7 modifiers**. My raw scan finds 442 `dmg_more` numbers on `dao`-hosted effects, 404 with magnitude ≥ 1, including 1, 1.5, 2, 3, 4 [R]. The audit's other six modifier names do not occur as keys in `combat_effects.json`; they are labels for engine keys | "≥ 1 means percent" is **not a safe rule**. §5.3 uses a per-record list |
| C10 | `EscRouter` in `src/ui/greybox/` | `src/ui/hud/esc_router.gd`: **14 outcomes**, 22 `return` lines, two priority orders (`tooltip_first`) [R] | Test the full truth table, not 14 cases |
### 0.2 Opinionated changes
| Decision | Plan | This proposal | Why it is better |
|---|---|---|---|
| Crates | 12 + napi | **15 libraries + 3 edge artifacts** (+ `sim-cli`, `sim-oracle-tests`) | `src/gameplay/session` is 84k lines and `world` is 97k [R]. The plan's `sim-session` and `sim-world` would each be a one-lane bottleneck. Splitting query, agency, text and save buys parallel lanes, and `&`-only access makes "queries never mutate" a compile error |
| Sim host | `std::thread` *or* `utilityProcess` | **`utilityProcess`, with a Rust thread inside** | A sim crash cannot take down the window or Steam; the port runs renderer to sim without passing through main |
| Native addons | One `desktop-napi` | **Two:** `napi-steam` (main) and `napi-sim` (utility) | Steam's DLL never loads in the sim process; each addon rebuilds alone |
| Hot frames | General frame streaming | **Three binary payloads only** (§3.2) | The game is turn-based. Nothing in the sim runs at 60 Hz. Playback interpolates locally |
| `SharedArrayBuffer` | Allowed on web | **Not used** | One worker, one client. Drops the COOP/COEP hosting requirement |
| World RNG | "Logical parity" | **Draw-order parity by default**, opt-out per step by signed deviation | A mismatch bisects to one season and one step. With "logical parity" only a 200-year soak can tell you something broke |
| Godot save reader | Wave 4 | **Two stages: oracle format in Wave 1, user import in Wave 4** | Transition vectors need Rust to load a Godot `pre_state` on day one |
| Prose | TypeScript l10n | **Rust `sim-text`** for chronicle, biography and quest prose; TS for UI chrome | The tick composes prose (`prose_composer.gd`, ~6k lines [R]) and the soak audits it headless |
## 1. Workspace, build and crate DAG
### 1.1 DAG (strictly downward)
```text
L0  sim-core       ids, Table, OrdMap, rng, math, gdcompat, Breakdown, TextNorm, SimError
L1  sim-data       -> core                       GameData, shards, DefId<T>, schemars
    sim-api        -> core                       Command, DTOs, FrontendBlock, frame structs
L2  sim-state      -> core data                  records, WorldDb, MoneyLedger, SessionState, projection hash
    sim-character  -> core data api              PURE stats, cultivation, items, crafting, beasts
    sim-text       -> core data                  PURE Tier-2 overlays, prose; input is explicit `ProseFacts` views
L3  sim-dao        -> core data api character    PURE Dao Do v5, 301-Way, side trees, allocator plans
    sim-save       -> core data api state        v2 envelope, Godot readers, migrations
L4  sim-combat     -> core data api character dao   PURE compile, fight, tribulation, rankings ("parallel")
L5  sim-world      -> L0-L4 except save          S1-S7, S8b, S10b, S11 rules, economy, sects, ties, MEMORIES, build_gen
L6  sim-events     -> world + below              event engine, quests, interaction, scripted, cast life
    sim-agency     -> world + below              S8.3 agency, travel, co-location, arcs, milestones
L7  sim-query      -> events agency + below      read-only views: &SessionState -> DTO
    sim-session    -> events agency save         Session, worldgen, pipeline, ticker, commands, god mode, meta
L8  sim-bridge     -> session query api          bytes-in / bytes-out dispatcher, ts-rs + layout export
Edge (cdylib)      sim-wasm -> bridge   napi-sim -> bridge   napi-steam -> (nothing)
Tools              sim-cli -> bridge   sim-oracle-tests -> everything (LOCKED)
```
- **`events` and `agency` are siblings.** `S8` calls events, then `S8.3` calls agency, then `S8_natal_sync` (a `build_gen` function in `sim-world`). Only `sim-session::ticker` knows that order. Shared vocabulary (`actor_claims`, `NpcArcs`) is data in `sim-state`.
- **Checked against live call sites [R]; four legacy knots must be untied:**
  1. `npc_memories` is written by `relationships`, `sects` and the S2 pass, so it lives in `sim-world`, not `sim-agency`.
  2. `event_store` flags and follow-ups are used by `items/treasure_effects`, cast life and world cycles. Storage moves to `sim-state::events`; crafting and items receive flags as inputs or return them in a plan. `cast_life_engine`, `scripted_world_events` and `evergreen_world_cycles` move from `world/` to `sim-events`.
  3. `InteractionRules` (pure) is read by crafting, market and world code. It splits: pure formulas to `sim-character::interaction_rules`, verbs to `sim-events`. The two `InteractionService` helpers called from sect politics and demographics move down with their data.
  4. `world_builder.gd` starts `NpcArcEngine`. World generation therefore becomes a composition in `sim-session::worldgen`: `sim-world::builder`, then agency bootstrap.
- **`query` cannot see `session`,** though it does read event and quest code (as live). The two are siblings. `query` takes `&SessionState`, plain data in `sim-state`. The 42k-line query surface can be ported without touching the command lane.
- **`napi-steam` depends on no sim crate.** Edge crates are leaves; CI fails if any library depends on one.
- **Enforcement:** `v2/tools/dag.toml` lists the allowed direct edges. `v2_check.py` compares it with `cargo metadata`; an extra edge fails even if acyclic. Only Tier-0 edits it.
- **Rejected:** *one crate per legacy system* (31): links slowly and invites cycles. *One big `sim`*: every edit recheck costs the whole tree and purity becomes a convention. *`wasm-bindgen` inside `sim-bridge`*: pulls JS glue into native tests.
### 1.2 `v2/Cargo.toml`
**`[workspace.dependencies]`: exact pins (`"=x.y.z"`). Only Tier-0 edits them.**

| Status | Pins |
|---|---|
| Compiled today for **both** msvc and wasm32 [S] | `serde 1.0.230` (derive), `serde_json 1.0.157`, `rmp-serde 1.3.1`, `indexmap 2.15.0` (serde; only `sim-core` may name it), `libm 0.2.16`, `bytemuck 1.25.2` (derive), `thiserror 2.0.24`, `schemars 1.2.3`, `ts-rs 12.0.1`, `lz4_flex 0.14.2`, `ruzstd 0.9.1`, `flate2 1.1.11` (`default-features = false`, `rust_backend`) |
| Looked up on crates.io, not yet compiled | `smallvec 1.16.7` (**not** 2.0.0-rc.2, which cargo reports as newest), `sha2 0.11.3`, `unicode-normalization 0.1.26`, `rayon 1.12.0` (optional, `sim-combat/parallel`), `clap 4.6.10` (`sim-cli`), `proptest 1.12.0` (dev) |
| Edge only, not yet compiled | `wasm-bindgen 0.2.130` (CLI version must match exactly), `napi 3.18.0` (`napi8`), `napi-derive 3.9.0`, `steamworks 0.13.1` (the plan's "steamworks-rs") |

```toml
[workspace]
resolver = "3"
members = ["crates/*", "edge/sim-wasm", "edge/napi-sim", "edge/napi-steam"]
default-members = ["crates/*"]              # plain `cargo check` never builds node or Steam
[workspace.package]
edition = "2024"
rust-version = "1.100"
publish = false
[workspace.lints.rust]
unsafe_code = "forbid"                      # bytemuck's derives still compile under this [S]
[workspace.lints.clippy]
disallowed_methods = "deny"
disallowed_types   = "deny"
unwrap_used = "deny"
expect_used = "deny"
panic = "deny"
wildcard_enum_match_arm = "warn"            # a new Command or Mutation must be handled, not swallowed
[profile.dev]
opt-level = 1
[profile.release]
opt-level = 3
lto = "thin"
codegen-units = 1
panic = "abort"                             # sim-cli, benches
[profile.release-node]
inherits = "release"
panic = "unwind"                            # catch_unwind at the FFI edge needs this
strip = "symbols"
[profile.release-wasm]
inherits = "release"
opt-level = "s"
```
- Every library crate has `[lints] workspace = true`. Edge crates write their own `[lints]` (`unsafe_code = "allow"`) because Cargo cannot partly override a workspace lint table.
- Every dependency that fails to compile for wasm32 is confined to `edge/` or a non-default feature. `cargo deny` bans `zstd-sys`, `cc`, `openssl-sys`, `tsify` and `getrandom` in the library graph.
### 1.3 Other config files
```toml
# v2/rust-toolchain.toml:  channel = "1.100.1", targets = [wasm32-unknown-unknown, x86_64-pc-windows-msvc], components = [clippy, rustfmt]
# v2/.cargo/config.toml
[target.x86_64-pc-windows-msvc]
linker = "rust-lld"
rustflags = ["-C", "target-feature=+crt-static"]
[target.x86_64-unknown-linux-gnu]
rustflags = ["-C", "link-arg=-Wl,-rpath,$ORIGIN"]
[build]
jobs = 2                                    # pooled slots; a solo run passes -j 16
```
**`v2/clippy.toml`** bans the items below; each is one `{ path = "…", reason = "…" }` entry whose reason names the replacement. Verified to fire on `f64::powf`, `f64::exp` and `HashMap` [S]. Tests may `unwrap`.

| List | Paths | Use instead |
|---|---|---|
| `disallowed-types` | `std::collections::HashMap`, `HashSet`, `indexmap::IndexMap` | `Table`, `OrdMap`, `BTreeMap`, `LookupMap` |
| `disallowed-types` | `std::time::Instant`, `SystemTime`, `std::cell::RefCell` | clock passed in; borrow table parts |
| `disallowed-methods` | `f64::` `powf powi exp exp2 ln log2 log10 sin cos tan atan2 tanh mul_add` | `sim_core::math` (`libm`; Godot is built `-ffp-contract=off`) |
| `disallowed-methods` | `slice::sort_unstable`, `sort_unstable_by`, `std::fs::read`, `write` | `gdcompat::sort_total`; bytes in, bytes out |

- `sim-core` holds the only `#[allow]`s for these; edge crates and `sim-cli` carry their own `clippy.toml`. `v2/.gdignore` is an empty file. `v2/pnpm-workspace.yaml`: `packages: ["apps/*", "packages/*"]`, `onlyBuiltDependencies: [electron, esbuild]`.
- **`.gitattributes`** (append at the end; last match wins). `eol=lf` alone would corrupt fixtures, as the existing `production/qa/**` rules already recognise [R]:

`v2/** text eol=lf`, then one line each of `v2/**/*.EXT -text !eol` for `png webp wasm ttdb sav bin gz ogg woff2`.

- **JS versions seen on npm today, pinned exactly at scaffold:** electron 45.8.2, three 0.188.0, react 19.3.1, vite 8.4.5, typescript 7.1.2, @playwright/test 1.66.1, vitest 5.1.2, @napi-rs/cli 3.13.0, electron-builder 26.18.0, gettext-parser 10.0.4. Confirm the typescript-eslint and TypeScript 7 pairing in W0; if it fails, pin the newest supported TS.
### 1.4 Layout
`v2/crates/*` (17), `v2/edge/{sim-wasm,napi-sim,napi-steam}`, `v2/packages/{bridge-types (generated), game-client, ui-kit}`, `v2/apps/{desktop,web}`, `v2/parity/{<cluster>.md, coverage_summary.json, oracle_deviations.json, sort_sites.json, locks.json, vectors/}`, `v2/{schemas,benchmarks}/`, `v2/code-map.json`, `v2/tools/{v2_check.py, oracle_diff.py, dag.toml, extractors/}`.

**Module rule:** one domain is one folder with `mod.rs` (public API, under 150 lines), `rules.rs`, `tick.rs`, `tests.rs`. A lane owns folders, never files inside another lane's folder.
## 2. Simulation core and persistence
### 2.1 IDs, tables and ordered maps
```rust
#[derive(Clone, Copy, PartialEq, Eq, Hash)] pub struct PersonId(NonZeroU32);   // no Ord, on purpose
impl PersonId { pub fn cmp_numeric(self, o: Self) -> Ordering; pub fn cmp_lex(self, o: Self) -> Ordering; }

pub struct Table<I: Id, T> {
    rows: Vec<Option<T>>,      // insertion order IS iteration order, as in a Godot Dictionary
    row_of: Vec<u32>,          // id number -> row, u32::MAX = absent; O(1) with no hashing
    ids: Vec<I>, live: u32, next: u32, version: u64,
}
// get -> Option<&T>;  require(id) -> Result<&T, SimError::MissingEntity>;  insert_new, remove (tombstone);
// put(id, T) keeps an existing row's position;  compact() keeps order and runs only at the end of S11
```
- Serde writes `"p4880"`. The prefix comes from the ID type, matching `WorldDB.TABLES` [R].
- **`OrdMap<K, V>`** wraps `IndexMap` and exposes only order-preserving removal. **`LookupMap<K, V>`** wraps `HashMap` and has **no iterator**, so unordered iteration cannot be written.
- **Singleton records become typed fields.** `w_meta`, `w_clock`, `w_npc_arcs`, `w_living_eras`, `m_books` and the rest are fields of `WorldSingletons` / `Books`.
- **Invariant for the oracle, not an assumption:** "table order equals ascending id number". It fails if Godot re-inserts a removed id. The importer always keeps file order; `sim-cli state-check` reports each table where the two differ.
- **Rejected:** *SlotMap* (C6). *hecs/bevy_ecs*: archetype moves reorder iteration. *Hand-written struct-of-arrays* as in today's `_s2_*` caches: those exist because Dictionaries are slow. Start with structs; add a column only after a profile shows the need.
### 2.2 Determinism kit (`sim-core::{rng, math, gdcompat}`)
- **RNG:** bit-exact PCG32 port of `native/fight_core/src/pcg32.hpp` (`randf` returns **f32**, uses `ldexp`, two draws) [R]. `randi_range` follows `randi_range_0` in `world_agency_solver.hpp:137` [R]. `randf_range` and `randfn` are **pinned by exported vectors, never from memory**: `rng_vectors.json` has 64 seeds × 256 draws per method.
- **Two stream kinds, as live:** the session stream (saved `seed` and `state`) and keyed streams (`stable_hash`, FNV-1a over UTF-8). `RngStreamId` names keyed streams; `keyed(&[Part])` hashes without building strings.
- **Injection:** `trait Rolls { fn randf(&mut self) -> f32; … }` implemented by `Pcg32`, `Scripted` (errors on underrun) and `Counting`. Solvers are generic over it, so release builds pay nothing.
- **Sorting:** `gdcompat::sort_total(v, cmp)` is a stable sort that, in debug builds, asserts neighbours never compare equal. `parity/sort_sites.json` lists every ported `sort_custom` and `sort` site with `lex`, `numeric` or `total-tuple`. A non-total Godot comparator is ported through `gdcompat::godot_introsort` (same algorithm as Godot's `SortArray`), **only where an oracle vector proves ties occur**; otherwise add the ID tie-break and record it.
- **GDScript semantics in one file:** `int(f)` truncation, `posmod`, `snappedf`, half-away `roundf`, `%` formatting, and `str(float)` where it feeds a hash key. JSON integers accept `3` and `3.0` (the `is_json_int` rule [R]).
- **Known limit:** Godot used MinGW `pow`/`exp`/`log`; v2 uses `libm`. Last-bit differences are expected, so discrete results match exactly and floats use the §5.2 tolerance. A discrete flip counts as "last-bit" only with a printed margin below 1e-12.
### 2.3 `WorldDb`: borrows first, batches only where needed
```rust
pub struct WorldDb { pub people: People, pub sects: Sects, pub places: Places, pub items: Items, pub ties: Ties,
    pub events: Events, pub money: MoneyBook, pub markets: Markets, pub auctions: Auctions, pub provinces: Provinces,
    pub quests: Quests, pub ratings: Ratings, pub projects: Projects, pub single: WorldSingletons, /* 22 Godot tables */ }

pub fn run_tie_tick(ties: &mut Ties, people: &People, sects: &Sects, now: AbsSeason, data: &GameData) -> TieNews;
```
- **The signature is the contract.** Each step takes only the tables it touches. Disjoint field borrows make the cache-version flags in `world_db.gd` unnecessary; its useful indexes (owner, tie, clan, relic) move inside their tables. No function in `sim-world`, `sim-events` or `sim-agency` takes `&mut WorldDb` except the ticker glue.
- **Indexed fields are private.** `Items::set_owner`, `People::kill`, `Ties::set_hook` update the record and its index together. `verify_indices()` rebuilds and compares after every step in tests.
- **`MutationBatch` is not the default write path.** Several live passes read their own writes: in S2, one death changes claims and succession for later people. Batching those would change results. It is used in exactly three places:
  1. pure-crate plans (craft, equip, allocate): `plan(&…) -> Result<Plan, Refusal>`, then `apply`;
  2. god-mode ops: validate all, then commit all;
  3. parallel evaluation (ratings, agency scoring): workers fill indexed slots, one thread applies in index order.
- **Unknown fields are errors in the oracle, warnings for users.** Records are typed structs. The importer reports unknown fields as `(table, field, count)`. The struct skeletons are **generated** from the Wave 0b state census (§5.1), so no lane guesses a record's shape.
### 2.4 `MoneyLedger` and escrow
```rust
pub enum Holder { Sect(SectId), Npc(PersonId), Pool(MarketId), Stash(MarketId), Player }
impl Ledger<'_> {
    fn transfer(&mut self, from: Holder, to: Holder, amt: f64, why: Cause) -> f64;   // returns what moved
    fn mint(&mut self, to: Holder, amt: f64, why: Mint) -> f64;   fn burn(&mut self, from: Holder, amt: f64, why: Burn) -> f64;
    fn escrow_in(&mut self, from: Holder, lot: LotKey, amt: f64) -> Escrow;            // #[must_use]
    fn escrow_out(&mut self, e: Escrow, to: Holder, why: Cause) -> f64;
    fn season_check(&self) -> Gap;
}
```
- **Invariant (Formula H):** `ΔM = minted − burned − player_net`, gap `< 1e-5`. M excludes the player's purse. A transfer touching the player moves whole stones (`floor`), as live [R]. Destination is validated before the source is debited.
- **Escrow is off-ledger but accounted.** `Escrow` has no `Clone` and its fields are private, and `escrow_out` consumes it, so paying twice does not compile. It **persists inside the lot record**, because saves happen mid-auction. `season_check` reports `ledger_gap` and `escrow_gap` separately, so the frozen formula stays comparable while leaks still show.
- Items on a lot are owned by `auction:<id>`, and by `claim:<…>` once unclaimed [R]; model both as `ItemOwner` variants. How held stones relate to M before settlement is **contract-to-confirm** in `parity/economy.md`; I did not trace that path in full.
- Purse and treasury fields are private to `sim-state`. A direct `linh_thach +=` elsewhere does not compile.
- **Property test:** 10,000 random op sequences including bid, outbid, refund, claim-box, detach, save/reload and per-lot restore. Both gaps stay within bounds and no holder goes negative.
### 2.5 Pure domain crates
**`sim-character`.** `StatSheet::build(ch: &CharacterView, sources: &[ModSource]) -> StatSheet`. Each effective stat has a `Breakdown` (labelled base / increased / more parts). Sources are sorted by a stable key before summing, so results are order-independent bit for bit, not merely approximately. Units are types: `Share(f64)` (0.08) and `Pct(f64)` (8.0), with no `From` between them. Mixing them in code does not compile. That alone would not have caught the Way 100× bug, which is wrong *data*, so every modifier also declares its unit in the registry and the loader checks it (§5.3).

**`sim-dao`.** One graph type serves Dao Do v5 (8,066 nodes / 8,933 edges) and the Ways (44,599 / 60,251 in 301 graphs):
```rust
pub struct Graph { xy: Box<[[f32; 2]]>, kind: Box<[NodeKind]>, csr_off: Box<[u32]>, csr_adj: Box<[u16]>, mods: ModSpans }
pub struct Ways  { index: Box<[WayMeta; 301]>, graphs: Box<[OnceLock<Graph>]> }   // decoded on first open
pub fn plan_allocate(g: &Graph, owned: &BitSet, want: &[NodeId], pts: Points) -> Result<AllocPlan, Refusal>;
```
`BitSet` keeps connectivity checks allocation-free. Node IDs persist as the numbers used in the data. The loader asserts the counts plus `map_sha256`, `layout_sha256` and `content_sha256` from `dao_do_map.json`.

**`sim-combat`.** One solver, three observers, so ranking and playback cannot drift (ADR-0015):
```rust
pub fn compile(b: &BuildInput, d: &CombatData) -> Result<Fighter, CompileError>;
pub fn fight<R: Rolls, S: Sink>(a: &Fighter, b: &Fighter, cfg: &FightCfg, rng: &mut R, out: &mut S) -> FightResult;
//  S = NullSink    ranking: events compile away
//  S = TraceSink   oracle: every event with full f64 and the draw count
//  S = RecordSink  playback: compact FightRecord (§3.2)
```
- Effects compile to flat `Op` lists; `(trigger, action)` is a `match` with no wildcard arm. `not_run` effects (633) compile to `Op::NotRun(reason)` and are reported, never dropped.
- **`parallel` feature:** `rate_batch(pairs) -> Vec<Outcome>` uses `par_iter().enumerate()` into indexed slots; each pair has its own keyed RNG. The test runs 1, 2 and 16 threads and compares bytes. The default build is single-threaded and is what wasm uses. `ratings_start` finishes its batch at once and stores it as pending; it is saved (`rating_pending`) and applied next season (C3).
- **Rating budget is data.** Parity runs use the live 2,400; 6,000 is a performance stress figure only.
- `tribulation` is a wave script over the same `fight`. Port `effect_runner`, `defence_path` and `types` from C++ (primary), with the `.gd` files used only for data flow.
### 2.6 Season pipeline (`sim-session`)
```rust
fn pass_season(s: &mut Session, mode: Mode) -> SeasonOut {
    player_pre(s, mode);          // Mortal only: technique, rent, cultivation, upkeep, aging
    s0_auctions(s);               // auto-resolve open auctions BEFORE the clock moves
    roll_clock(s);                // season += 1, year roll; expire flags; event cleanup; Mortal: yearly + start hooks
    ratings_apply_previous(s);    // last season's batch, in fixed pair order
    let news = ticker::tick(s);
    player_post(s);  market_after(s);   // Mortal: sect, widow, refunds, ties, beasts, quests; then manuals and leaks
    ratings_start(s);  bump_revision(s)
}
```
- `Mode::{Mortal(Focus), WorldOnly}` replaces two hand-copied Godot functions, so observer and mortal seasons cannot diverge. The exact Mortal order, including the natal nourishment and hook gating between these calls, is contract `parity/session.md`, taken line by line from `game_session.gd:1548` onward.
- **Ticker steps keep the live trace and profiler names [R]** (`S8_living_era` is new; that call is untimed today): `S1, S2_spring, S2_people, S3_sects, S4_admission, S4b_beasts, S5_duels, S6_map_prod, S6_provinces, S6_abode, S6_beasts, S6_map_change, S7_economy, S7a_money, S7b_auctions, S8_interaction, S8_event_engine, S8_scripted, S8_cast_life, S8_living_era, S8_evergreen, S8_marriages, S8_3_agency, S8_natal_sync, S8b_ties, S9_traits, S10_news, S10b_ages, S11_prune`. `S9` and `S10` are empty markers today; keep the names, write no code. `S11` is staggered by season: spring people and events, summer items, autumn clutter, winter cast and auctions.
- Godot's coarse trace marks map onto this list: `S7_money` covers `S7a` and `S7b`; `S8_interact_events` covers every `S8_*` step.
- The list is `const STEPS: [(StepId, StepFn); N]`. Tests assert its order, and `sim-cli tick --stop-after S5_duels` dumps state mid-season for bisecting.
- **Commands:** `Session::run(Command) -> Result<Outcome, SimError>`. `Command` is one enum of struct variants. `Outcome { ok, lines, events, news, achievements, revision }` mirrors live `GameSession.run`. A refused rule is `ok: false`, not `SimError`; `SimError` means a defect or corrupt data.
- **Long jobs** (`closed_door`, `run_until`, seclusion, benchmark) are iterators that yield per season, so progress, cancel and auto-pause share one mechanism on both platforms.
- **God mode:** snapshot, apply, `intervention_check`, commit or roll back. The three divine checkpoints are stored as encoded save bytes, not live clones.
### 2.7 Persistence (`sim-save`)
**Row format first, because it sets the size.** One Y200 state is 36.9 MB as JSON but 16.4 MB in Godot's key-interned `TTDB` [R]. MessagePack with named maps keeps field names in every row and shrank my test data only to 84 % of its JSON size [S], so it would be about 31 MB. **Decision:** the large tables (people, events, items, ties, ratings) are stored as `{ fields: [names], rows: [positional arrays] }`; everything else uses named maps. If `fields` equals the current list, rows decode directly; otherwise a slow path maps by name and applies defaults, so old saves still load.

**Codec.** Measured on 6.07 MB of msgpack made from three real data files, one thread [S], then scaled linearly to 16.4 MB. **This is an estimate from static data, not a real save.** Named maps everywhere would roughly double the time columns.

| Codec | Ratio | Encode / decode | Y200 encode | Y200 decode | Verdict |
|---|---:|---:|---:|---:|---|
| **`lz4_flex` frame** | 2.36 | 10.3 / 4.6 ms | **~28 ms** | ~12 ms | **v2 writes this** (~7 MB file against 4.8 MB today) |
| `ruzstd` Fastest | 2.62 | 50.8 / 13.8 ms | ~137 ms | ~37 ms | Encode alone breaks 100 ms; decode Godot saves only |
| `flate2` level 6 | 3.70 | 124 / 11.5 ms | ~335 ms | ~31 ms | Only for sharing a save file |

Adding msgpack encode (~17 ms) and SHA-256 (~6 ms) puts **save near 50 ms**. **Load is the open question:** decoding msgpack into a generic value scales to ~123 ms; typed decoding should be faster but is unmeasured. S4 decides. The web target is 250 ms.

**v2 envelope:** `"TTD2"` | `u16 format` | `u16 flags` | `u32 raw_len` | `[u8; 32] sha256(raw)` | LZ4 frame of the msgpack `SaveFile`.
```rust
struct SaveFile { meta: SaveMeta, defs: DefTable, session: SessionSave, world: WorldSave, frontend: serde_json::Value }
```
- **`DefId<T>` never reaches disk.** `DefTable` is a save-local list of canonical strings; records store an index into it. A missing definition loads as a typed warning with the per-domain fallback from `parity/save.md`, or an error when required.
- **Bounds, checked in this order:** file ≤ 64 MiB (as today), `raw_len` ≤ 256 MiB before allocation, `Read::take(raw_len + 1)`, SHA-256, `rmp_serde` depth limit 128 (v2 records are shallow). Collection lengths never pre-allocate more than the bytes left (custom bounded visitor). The Godot readers keep the live depth cap of 1024 and use an explicit stack, not recursion.
- **`FrontendBlock`:** 9 top-level keys (`outliner_pins`, `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`, `observer_last_run_speed`, `observer_auto_pause`, `observer_drawer_open`, `map_traveler_filter`, `observer_map_lens`), and 19 sub-keys in `observer_auto_pause`: 17 triggers + `preset` + `spoiler_safe_duels` [R]. It is saved as raw JSON and decoded **field by field**, so one bad value resets one field. `clear_life()` resets `focus_baselines` and the two `once_*` keys. Defaults come from the `story` preset, which already overrides the code constant for `watched_npc_major_bond` (true in code, false in the preset [R]). It also accepts the legacy alias `map_lens`.
- **Atomic write** is the host's job (`napi-sim`, `sim-cli`, or OPFS in the worker): temp file, flush, rename, keep one `.bak`, quarantine corrupt files. `sim-save` only sees bytes.
- **Projection hash:** SHA-256 over canonical bytes. Reproduce the exclusions of `WorldTicker.sim_projection_hash` (observer state, watch flags, watch-only retention [R]). v2 hashes compare v2 to v2; Godot comparison uses the canonical state diff, because Godot's hash covers Variant layout.

**Godot readers:** only `SAVE_VERSION == 3`, as live [R].

| Stage | Formats | Purpose |
|---|---|---|
| **Wave 1** | `TTDB` v1: magic, version byte, `u32` length, zstd frame of `var_to_bytes` (body spec: Godot `core/io/marshalls.cpp`, Variant binary encoding) | Oracle pre-states with full `f64`. The extractor calls `SaveBinaryCodec.encode`, which always writes v1 [R] |
| **Wave 4** | `TTDB` v2 (`TKV2` body; the spec is `encode_ttdb_v2` at `native/world_core/src/world_sim_core.cpp:22029`), gzip-JSON, plain JSON | Player save import |
## 3. Bridge, Electron, WASM and Steam
### 3.1 DTO pipeline
- **`ts-rs` is the only source.** `cargo run -p sim-cli -- export-bindings` writes `packages/bridge-types/src/gen/`. CI regenerates and fails on any diff. `tsify` and `serde-wasm-bindgen` are banned.
- **One wire format:** UTF-8 JSON bytes, identical on desktop and web. The renderer calls `JSON.parse`.
- **DTO rules (lint in `v2_check.py`):**
  1. **No bare `i64`/`u64`.** `ts-rs` emits `bigint` for them [S], while `JSON.parse` yields `number`: a type that lies. Use `u32`, `f64`, or `SafeInt` (rejects beyond 2^53, exports as `number`).
  2. Enums are `#[serde(tag = "kind", rename_all = "snake_case")]` with struct or unit variants. This exports as a clean TS union [S].
  3. Non-finite floats fail in debug and serialise as `null` in release.
  4. `Option` is `T | null`, never a missing key.
  5. IDs export as branded strings (`PersonId = string & { __b: "person" }`).
- **Typed queries:** `define_queries! { CharacterSheet(CharacterReq) -> CharacterDto, … }` generates the Rust dispatcher and the TS `QueryMap`. Adding a query is one line plus one function. The 276 legacy queries are grouped by window; Wave 0b marks the unused ones as dropped.
### 3.2 Binary payloads
| Payload | When | Content |
|---|---|---|
| `FightRecord` | Once per fight | Event rows `{t_ms: u32, actor: u8, kind: u8, id: u16, value: f32, hp_a: f32, hp_b: f32, flags: u32}` plus a JSON side table for names |
| `MapAgents` | Once per season, or lens change | `{person: u32, from_xy: [f32; 2], to_xy: [f32; 2], style: u32}` |
| `GraphBlob` | Once per graph open | Node positions, kinds and edges for instancing |

Everything else is JSON. Structs are `#[repr(C)]` + `Pod` + little-endian, 4-byte aligned, no 64-bit fields, no implicit padding (`Pod` refuses it). `const` asserts pin each offset. Header: `magic, layout_hash, kind, count, stride`. `FRAME_LAYOUT` (offsets, strides, hash) is generated from `offset_of!` into `packages/bridge-types/`; the client rejects a wrong `layout_hash`, which catches a stale `.node` file.
### 3.3 Desktop processes
```text
main process                          utilityProcess "sim"                    renderer (sandboxed)
  napi-steam (Steam actor)              napi-sim
  window, menus, paths, updates           ├ JS: port <-> addon
  creates MessageChannelMain  ─ port1 ──► │   ThreadsafeFunction
                              └ port2 ────┼──────────────────────────────►  GameClient
                                          └ Rust thread "sim" (owns Session)
```
- **Why a Rust thread inside the utility process:** the JS side stays responsive during a tick, so `cancel` sets an `AtomicBool` at once instead of queueing behind the work.
- **Rust API:** `start(data_dir, save_dir, on_message)`, `post(bytes)`, `cancel(job)`, `shutdown()`. Requests go through a bounded `std::sync::mpsc` channel. Every request runs in `catch_unwind`. A panic marks the session **poisoned**: later commands return `SimError::Poisoned`, the UI offers the last autosave, and main restarts the utility process.
- **"Transfer" is a copy across processes.** Electron's `MessagePortMain` transfer list accepts ports, not `ArrayBuffer`s, so payloads are cloned [W0]. Size for one copy: `FightRecord` target ≤ 256 KB. Do not claim zero-copy.
- **Banned by lint:** `sendSync`, `Buffer::from_external`, `SharedArrayBuffer`, `remote`, `nodeIntegration: true`. The preload exposes exactly `getPort()` and `platform` (Steam, window, open-external).
- **Rejected:** *thread in the main process*: every message crosses main's event loop, which also pumps Steam and windows, and a native abort kills everything. *Local WebSocket*: opens a port and triggers firewall prompts.
### 3.4 One `GameClient`
```ts
export interface GameClient {
  run(cmd: Command, o?: { onProgress?: (p: Progress) => void; signal?: AbortSignal }): Promise<Outcome>;
  query<K extends keyof QueryMap>(k: K, req: QueryMap[K]["req"]): Promise<QueryMap[K]["res"]>;
  frame(kind: FrameKind, req: FrameReq): Promise<DataView>;
  save(slot: string, fe: FrontendBlock): Promise<SaveMeta>;   load(slot: string): Promise<LoadReport>;
  setLocale(l: Locale): Promise<void>;
  on(ev: "revision" | "pause" | "fatal", fn: (e: ClientEvent) => void): () => void;
}
```
- One implementation (`PortClient`) over a `MessagePort`-shaped transport. Electron hands it a real port; the web build hands it the worker. A **`ReplayClient`** serves recorded oracle DTOs, so Wave 2–3 UI lanes run without a finished sim.
- **One command at a time.** A second `run` rejects with `Busy`, matching `_is_any_job_busy` [R]. Queries queue behind a running season (≤ 10 ms target). Between seasons of a long job the actor answers pending queries.
- **Cache:** key is `(revision, locale, kind, req)`. A new revision invalidates everything; there is no per-query invalidation to get wrong.
- **WASM worker:** `sim-wasm` exports `init(ptrs)`, `post(bytes) -> bytes`, `step() -> bytes`. The worker loops `step()` and yields through `MessageChannel` between seasons. Data JSON is fetched as one versioned pack; art streams from static hosting (`assets/` is 2.0 GB [R] and is never bundled). Saves go to OPFS through the same `SaveIo` interface.
### 3.5 Steam and packaging
| Topic | Rule |
|---|---|
| Init | First statement in `main.ts`: `restart_app_if_necessary(APP_ID)`, then `Client::init`, then command-line switches, then `app.whenReady()`. Init failure logs and the game runs without Steam |
| Pump | `setInterval(run_callbacks, 33)` on main. Every callback body is `catch_unwind(AssertUnwindSafe(…))`; a panic disables that feature and logs |
| App ID | No `steam_appid.txt` in release. Packaging fails if one exists |
| Overlay | `--in-process-gpu` is an **opt-in** launch option, never a default. W0 records overlay behaviour on this PC's GPU |
| Cloud | Steam Auto-Cloud on `userData/saves/` only. Settings, logs and caches live elsewhere. At startup, a zero-length or bad-hash save falls back to `.bak` and is reported, never uploaded over |
| Rich Presence | Realm, year and mode, set from `Outcome` events at most once per season. Only localisation tokens go to Steam, never free text |
| Deck | Steam Input actions through `napi-steam` feed the same `InputAction` enum as the keyboard. `navigator.getGamepads()` is a web-only fallback. The 1280×800 layout is in the Playwright matrix |
| Packaging | `electron-builder` `dir` target. `asar` holds JS only; `.node`, `.dll`, `.so` and media are unpacked so Steam patches stay small. Fixed `productName`. No `electron-updater`. Fuses: `runAsNode` off, asar integrity on |
| Linux | `$ORIGIN` rpath; `ldd` check on both `.node` files; Steam Runtime container smoke in Wave 4 |
| Background | `disable-renderer-backgrounding` and `backgroundThrottling: false`, so observer mode keeps running |
## 4. Frontend, rendering, localisation and audio
### 4.1 Shell and zero-collision routes
Each window is a folder and nothing else is edited to add one:
```ts
// apps/web/src/ui/windows/market/route.ts
export default defineWindow({ kind: "market", host: "panel", query: "MarketView", load: () => import("./MarketWindow") });
```
`registry.ts` uses `import.meta.glob("./windows/*/route.ts", { eager: true })`; routes are tiny and components lazy. A test asserts the kinds equal `ui_contract.json`. Strings go in the existing `.po` files through one Tier-0 merge per wave.

**All 42 files of `src/ui/windows/` [R]:**

| Disposition | Files |
|---|---|
| **Panel routes (16)** | `character`, `inventory`, `relationships`, `rankings`, `sect`, `province` (kind `provinces`), `wiki`, `codex`, `quests`, `news`, `beasts`, `market`, `barter`, `economy`, `character_finder`, `world_legends` |
| **Full-screen routes (6)** | `abode_screen`, `tribulation_screen`, `succession_screen`, `refining_window`, `talisman_screen` (kind `talismans`), `auction_house` (kind `auction`) |
| **Overlays (8)** | `centre_window` (Z7 event card), `god_mode_drawer`, `observer_journal_window`, `perk_picker_overlay`, `places_panel`, `map_context_menu`, `game_menu`, `companion_material_picker` |
| **Components, `ui-kit` (6)** | `item_card_view`, `focus_comparison`, `build_preflight_strip`, `illustrated`, `place_land_plate`, `text_panel` |
| **Host or helper (6)** | `window_host`, `full_screen_host`, `game_window`, `window_ui_helpers`, `wiki_data` (becomes a query), `non_combat_vfx_fx` (becomes `render/fx`) |

With `dao_do` (from `src/ui/dao_do/`) that is **23 routed kinds**, which matches the 23 arms of `read_window` [R]. Route aliases (`legends`) come from the contract.

- **State:** one small store for shell state (stack, focus, pins); everything else comes from `useQuery(kind, req)`. No component holds sim state. ESLint bans `three` under `ui/` and `react` under `render/`.
- **`WindowHost`** is a pure reducer: `open | back | forward | close | refresh | reset`. History is 20 entries from `ui_windows.json.history_max` [R]; opening after `back` drops the forward tail; scroll position is stored per entry. **`FullScreenHost`** is a second reducer with suspend/resume and a "leave with unsaved plan?" guard (Dao Do plans, refining bench).
- **`EscRouter`** is a pure `pick(state)`. The oracle exports the **whole truth table**: 13 booleans × 5 focus values = 40,960 rows, a few milliseconds in Vitest. One window-level `keydown` listener calls it; components never handle Escape.
- **Tooltips (ADR-0005):** one `TooltipLayer` portal holds a stack of `{sourceId, content, locked}`. Rules live in a pure `tooltipReducer`: hover delay, lock, nested child, close only above the hovered level. Content is a `Breakdown` or glossary DTO. Every tooltip opens by keyboard focus and uses `aria-describedby`.
- **Theme:** `data-theme="rosewood"` tokens generated once from `rosewood_theme.gd` and `ui_scale.gd`. Scale by `rem`: floor 1280×720, growth above 1080p, never smaller text. Missing art shows the magenta `PLACEHOLDER`, never a stand-in.
### 4.2 Localisation and IME
| Text | Owner | Mechanism |
|---|---|---|
| UI chrome (8,574 keys per strict locale, 19 `msgctxt`, 6 plurals [R]) | TypeScript | Vite plugin compiles `.po` to typed JSON; keys are a TS union, so a typo fails `tsc`. `t(key, params)`, `tn(...)` |
| Names, descriptions, events, chronicle, biography | Rust `sim-text` | Lazy Tier-2 sidecars (`assets/data/l10n/<locale>/<domain>.json`) handed in as bytes. Active and fallback locales stay cached |

- **Live switch:** `setLocale` swaps the overlay, clears the query cache, refetches visible windows. Locale is not part of sim state or its hash (tested).
- **DTO text is data:** `RichText = Vec<Span { text, style?, link?: EntityRef }>`. No BBCode or HTML crosses the bridge, and `dangerouslySetInnerHTML` is lint-banned.
- **Gates:** `en` and `vi`: zero `[MISSING:`, zero raw `{token}`, both statically and in Playwright text dumps. `zh_CN`: no raw tokens, CJK font loaded, untranslated count not above the baseline (5,012 of 8,574 keys exist [R]), Beta label. `en_PSEUDO` stays as the overflow test.
- **`TextNorm`** exists once, in Rust: NFC, diacritic folding for search, DOS-reserved and 64-byte slot stems. Search is a query, so TS needs no second copy.
- **Vietnamese input.** Unikey and EVKey usually send Backspace plus Unicode key events and **do not fire composition events**, so `isComposing` alone is not enough [W0]:
  1. Text fields are uncontrolled. Never write to `value` during typing. Normalise on blur or submit.
  2. No global shortcut fires while a text field has focus, including Backspace-as-back. Escape follows `text_blur`.
  3. Still ignore `isComposing` and `keyCode === 229` for TSF and Chinese IMEs.
  4. CI replays recorded Telex/VNI event sequences ("Nguyễn", "Đạo Đồ", "thường"). Wave 1 does a manual check with the real tools; Wave 5 repeats it.
### 4.3 Three.js rendering
```ts
export interface SceneRenderer {
  readonly caps: { maxTexture: number; backend: "webgpu" | "webgl2" };
  createScope(name: string): ResourceScope;
  mount(view: SceneView, canvas: HTMLCanvasElement): void;  unmount(): void;
  render(dt: number): void;  resize(w: number, h: number, dpr: number): void;  stats(): GpuStats;
}
export interface SceneView { init(r: SceneRenderer, s: ResourceScope): Promise<void>; update(dt: number): void; setProps(p: unknown): void; }
```
- **Default backend is `WebGPURenderer` with `forceWebGL: true`.** WebGPU is a setting. One backend is tested on every machine, SwiftShader CI matches what ships, and the Steam overlay has fewer unknowns. TSL still leaves WebGPU open.
- **The fallback is a fork, decided once.** TSL node materials do not run on the classic `WebGLRenderer`, so "one-file fallback" is honest only if materials are few. All materials therefore live in `materials/` behind a fixed list of **at most 12**: terrain, border, water, essence weave, sprite atlas, label, graph node, graph edge, sky, glow, ward, dissolve. If the W0 leak spike fails, write `webgl_renderer.ts` with 12 GLSL twins and **delete** the TSL path. Never maintain both.
- **`ResourceScope`** is the only way to create GPU objects: `scope.geometry()`, `.texture()`, `.material()`, `.target()`. `dispose()` frees in reverse order; shared atlases are ref-counted. ESLint bans `new THREE.*Geometry|*Material|*Texture` outside `render/core`. One renderer and one canvas live for the whole session; views swap, which avoids the context-recreation leaks. The gate is 30 mount/unmount cycles with zero change in `renderer.info.memory` after a two-cycle warm-up.
- **On-demand rendering:** Map and Dao Do draw only when dirty (camera, hover, animation).

| View | Design |
|---|---|
| **Map** | Terrain quadtree from the existing painted layers; border mesh from the province-ID grid; 705 labels from a baked atlas in one instanced draw with collision avoidance in JS; travellers as one instanced sprite batch interpolated between `from_xy` and `to_xy`. Picking reads the province-ID grid on the CPU |
| **Dao Do / Way** | Instanced nodes and edges, three LOD bands, icons from an atlas, hover and allocated state in one per-instance attribute. Notable labels are DOM, visible ones only (≤ 60). Budget: ≤ 30 draw calls for the full 8,066 nodes |
| **Fight P4a** | Fixed-step playback over `FightRecord`: seek, pause and speed derive from `t`, so scrubbing is exact. Portrait-frame fighters. VFX scope is all 668 arts, 57 wards, 27 talismans and 23 bosses. `vfx_recipes.json` already describes each art as an archetype (28 in total) plus timed `beats` with a stroke style [R], so the port is 28 archetypes and one beat interpreter with TSL glow, not 668 effects. How much of the 17k-line drawing layer sits outside the recipes is for Wave 0b to measure [W0] |
| **Fight P4b** | Implements the same slot interface; no P4a code changes |
```ts
export interface FighterVisual { load(id: FighterArt, s: ResourceScope): Promise<void>; pose(p: Pose, t: number): void;
  anchor(a: "hand" | "core" | "head" | "ground"): Vector3; flash(k: HitKind): void; }   // P4a PortraitFrame | P4b PaintedLiving | Chibi
```
VFX attach to `anchor()`, never to a portrait rectangle; that is what makes the slot replaceable. Flashes pass through one limiter (≤ 3 per second, zero under `reduced_motion`).
### 4.4 Web Audio (5 buses: Master, Music, Ambience, SFX, UI)
- Graph: `voice Gain → bus Gain → duck Gain → Master Gain → limiter`. User volume, ducking and fades use **separate** gain nodes, so they never overwrite each other.
- All behaviour reads `audio_config.json`: 9 music pools, 5 ambience pools, 67 tracks, 37 SFX cues, 9 UI cues [R]. Fades 2.2 s and 0.9 s on interrupt; silence gaps 4–12 s; long-remaining 60 s; per-pool repeat memory of 5; previous track excluded on switch.
- **Music and ambience stream through `HTMLAudioElement` → `MediaElementSource`**; only SFX are decoded. A decoded four-minute stereo track is about 90 MB, so an `AudioBuffer` LRU of 16 tracks would break the RSS budget. SFX LRU is 64 buffers, as live [R].
- Voice caps: 8 SFX, 4 UI, 6 combat, 2 + 2 A/B decks. The lowest-priority oldest voice is stolen with a 10 ms ramp.
- `CombatSfxMixer`: 4 stem layers, 40–60 ms cooldowns, ±3 % pitch jitter, tier-3 duck −9 dB (−2 dB at fast speed) for 1,350 ms [R]. It consumes playback events, so a seek calls `silence()` and emits nothing for skipped time.
- **`MusicPlayerWidget`:** play/pause, skip, track title, pool toggles and volume, driven by `track_started`, `track_ended` and `pool_changed`. It clears its title during silence gaps.
- Cues come from typed `Outcome.events` through one table, not by matching words in text. Audio uses its own random source. `AudioContext` resumes on the first gesture; headless tests use `OfflineAudioContext` and assert peaks, gaps and click-free ramps.
## 5. Oracle, mutation gate and agent operations
### 5.1 Wave 0b extractors (`v2/tools/extractors/`)
All run against tag `oracle-ref-v1` with the native backend, `TTD_DISABLE_DATA_CACHE=1` and an empty `user://`. Each output starts with `{ref_commit, dll_sha256[], data_sha256, godot_version, extractor_sha256}`; `oracle_diff.py` refuses to run on any mismatch.

| Extractor | Output | Contents |
|---|---|---|
| `export_data_summary.py` | `data_summary.json` | For every JSON: key paths, types, counts, numeric ranges, duplicate raw keys, canonical SHA-256; plus `check_data_refs.py` results |
| `export_primitives.gd` | `rng_vectors.json`, `gd_semantics.json` | RNG per method, `%` formatting, `snappedf`, `str(float)`, sort ties, `stable_hash`, `TextNorm` |
| **`export_state_census.gd`** | `state_census.json` | Every `(table, field) → types, count, min/max, example` over Y0–Y200 checkpoints of 4 presets plus a scripted mortal life. **Generates the Rust record skeletons** |
| `export_formula_combat_oracle.gd` | `combat/*.json.gz` | (a) full-precision traces with draw counts, (b) one causal pair per runnable effect, (c) RNG batches |
| `export_oracle.gd` | `vectors/<action>/*.ttdb` + `.json` | Transition vectors (below) |
| `export_tick_steps.gd` | `ticks/*.ttdb` | State, RNG state and canonical diff **after every ticker step** for 12 chosen seasons |
| `export_queries.gd` | `queries/*.json.gz` | Query outputs at 6 fixed states in `en` and `vi`; feeds `ReplayClient` too |
| `soak_envelope.py` | `soak_envelope.json` | Reads the 35 distinct `pass_*` keys from the cycle 15 reports [R] plus numeric bands from all presets and seeds |
| `export_ui_contract.gd` | `ui_contract.json`, `esc_truth.json` | Kinds, hosts, controls, string keys, shortcuts, actions per window, the Escape table; no layout pixels |

Godot can run `-s` scripts from a folder that has `.gdignore` [S], so the extractors may live under `v2/`.

**`export_oracle.gd`** does not hand-list actions. It parses the `_ACT_*` constants and `match` arms, adds the `turn_controller` verbs, `god_mode_ops` and direct `session.run` calls, and **fails if any name has no scenario**. It calls `resolve_session_action(session, action, args, cb)` itself, so positional-argument quirks (`buy_bulk` reads `args[1]`; `track_set_rumor` takes a dictionary) are captured. Each action gets at least one success, one refusal and one boundary case. A vector is `{pre.ttdb, rng, command, args, outcome, canonical_diff, invariants}`; the Rust side maps args with one generated `from_legacy(action, args) -> Command`, used by tests only.
- **One hook must land before the tag.** `WorldTicker` records step names but offers no callback, and its S8 sub-steps have no trace point at all [R], so mid-tick state cannot be exported from a frozen build. Add a null-by-default `step_hook: Callable` called at each step boundary, prove it neutral (same `sim_projection_hash` with and without), then tag.
- **Combat traces use the existing probe build.** `build_py.sh` already compiles `FC_PROBE_ENABLED`, which gives scripted rolls and draw counts [R]. No new C++ is needed for the RNG side; only full-precision event output must be checked.
### 5.2 What "equal" means
| Tier | Applies to | Rule |
|---|---|---|
| **E: exact** | Strings, IDs, integers, booleans, order of lists and news, RNG state after the step | Identical |
| **F: float** | All `f64` | `abs ≤ 1e-9` or `rel ≤ 1e-12`; legacy 62 fixtures at 1e-6 |
| **C: causal** | 70 Dao Do effects, 379 trigger-action pairs, 633 `not_run` | Turning the effect on changes the same outputs, same sign, tier F size; `not_run` changes nothing |
| **D: distribution** | Ranking batches, whole-world soaks | Win rate within ±1.5 points by Wilson 95 % interval, KS test on `t_ms` and HP; soak bands from `soak_envelope.json` |

- **±1.5 points needs about 4,300 fights per matchup** at a 50 % win rate, so tier D runs on 40 chosen matchups. Everything else is proven by tiers E and F.
- **Order of trust:** primitives → formulas → per-step ticks → single actions → soak. A lane may not debug a soak while a lower tier is red.
- `oracle_diff.py` prints the first divergence only (season, step, table, id, field, expected, got, draws used), then a count per field. Exit codes: 0 clean, 1 diff, 2 hash mismatch, 3 deviation needs signature.
### 5.3 `oracle_deviations.json`
```json
{ "id": "DEV-0001", "title": "Way modifiers stored as percent, read as share", "status": "awaiting_user_ruling",
  "source": "gameplay-fun-fatigue-quad-audit-2026-12-23.md P0 #1", "scope_file": "parity/dev/DEV-0001.records.json",
  "affects": ["combat/**", "ratings/**"], "expect": "computed", "proof": "sim-oracle-tests::dev_0001",
  "signed_by": null, "signed_at": null, "expires": "Wave 5" }
```
**DEV-0001 needs care, because both games read the same `../assets/data`.**

- **Recommended: fix the data before tagging.** Correct `waves.json.gz` and re-export `combat_effects.json`, regenerate `cast_ratings.json`, then tag. Both engines are then right and the entry closes as `resolved_upstream`: a record, not a live exception.
- **If the user defers:** v2 matches the frozen behaviour. The later fix is a data change plus a re-tag, never a hidden loader rule.
- **Either way, a per-record list is generated:** `{effect, record, modifier, stored, intended, evidence}`. Modifier keys come from `parse_mod_key` in `pack_common.hpp`, not from the audit's labels. The rule text ("+8 % attack") decides, not the size of the number, because some values ≥ 1 may be real shares (C9). Ambiguous rows go to the user. Reconcile the 401/156, 623/189 and 404 counts first; they count different things.
- `t23_movements_exact.json` encodes `dmg_more: 20` as ×21. That is correct arithmetic for a share of 20, so the fixture stays: it tests the engine, and the engine is not the bug.
- After the ruling, `effect_compiler` and `sim-data` both reject a modifier whose declared unit disagrees with its rule text.
- Audit items 2–4 (missing life facts, capstone prices, `not_run` notables) get DEV-0002 to DEV-0004. **Only the user signs.** An unsigned deviation fails the gate.
### 5.4 Gate 0.5: mutation test
Apply 20 mutants, one at a time, in a scratch worktree of the tag. Each must turn the named tier red. Rows with a commit hash re-open a real fixed bug; the rest are **synthetic**, aimed at rules a port is likely to get wrong. Before the gate, Wave 0b replaces synthetic rows with real fixes until at least 14 are real.

| # | Mutant (original fix) | Caught by | # | Mutant (original fix) | Caught by |
|---:|---|---|---:|---|---|
| 1 | Status timer or debuff not cleared (`3e76398cc`) | E trace | 11 | Ratings applied in-season instead of one season late | Tick step |
| 2 | Crit or trigger-crit draw order swapped (`fight_engine.hpp` crit block) | RNG state | 12 | Tie tick uses string order for IDs | Tick step |
| 3 | `extra_elements` conversion off (threshold 0.15) | C causal | 13 | Master kills disciple with no fallout (`5e225e476`) | Soak envelope |
| 4 | `settle_talismans` draws moved | RNG state | 14 | KD overshoot (`9f3762d69`) | Soak envelope |
| 5 | `defeat_check` phase skipped | E trace | 15 | Save/reload divergence (`86e54d6f8`, `0f41feec5`) | Split-run hash |
| 6 | `not_run` effect silently runs | C causal | 16 | Stale divine checkpoint after load (`7923300e9`) | Vector `god_mode_op` |
| 7 | Share and percent swapped on one modifier | F formula | 17 | Observer watch flag changes the sim | Projection hash |
| 8 | Formula H: stones lost on transfer to an invalid holder (`d20279539`) | Ledger invariant | 18 | One malformed frontend field fails the whole load | Frontend vectors |
| 9 | Auction refund dropped on detach | Escrow gap | 19 | Raw Vietnamese in English text (`471567bfe`) | Query text dump |
| 10 | Auctions resolved after the clock roll | Tick step | 20 | Escape closes the panel before the tooltip | Escape truth table |

A survivor means adding a vector, not signing an exception. An exception is allowed only for a class outside the oracle's reach (pure visuals), and the user signs it. The commit hashes are starting points taken from the log; the lane confirms each exact hunk. Then 1–2 Track B QA lanes look only at survivors.
### 5.5 Holdout, locks and checks
- **Fresh-seed holdout:** at each gate the orchestrator, not a lane, draws 8 seeds from the OS, runs frozen Godot, compares, then publishes the seeds. A failing seed joins the permanent vectors. No holdout file exists in the repo to overfit to.
- **Locked paths:** `crates/sim-oracle-tests/**`, `tools/oracle_diff.py`, `tools/extractors/**`, `tools/dag.toml`, `parity/vectors/**`, `parity/oracle_deviations.json`, `[workspace.lints]`, `clippy.toml`, ESLint config. The repo's existing hook installer (`tools/dev/install_git_hooks.py`) gains a check that rejects a commit touching them without a `Tier0-Approved:` trailer. A trailer can be forged, so **CI also compares their hashes with `parity/locks.json`**, and the gate audit reads that diff.
- **Honesty check:** removed or ignored tests, a raised tolerance, new `#[allow]` lines and shrinking test counts are listed automatically for the auditor.

| `v2_check.py` | Budget | Runs |
|---|---|---|
| default (fast) | < 15 s warm | `cargo check` + clippy + nextest for **changed crates and direct dependents**, `tsc`, ESLint on changed files, file size, DAG, locks |
| `--ci` | ~8 min, sharded | All of it, plus wasm32 build, native-vs-wasm hash of a 40-season run, thread-count test, bindings and schema diff, `cargo deny`, data round-trip, tiers E/F/C, web unit tests, Playwright smoke |
| `--gate N` | Uncontended | `--ci`, tier D, soaks, holdout, benches, leak test, full Playwright matrix |

Hard limits: 800 lines soft, 1,200 hard, excluding generated code and pure tables. It prints failures first, one line each, with the exact command to reproduce.
### 5.6 471-suite manifest
`coverage_summary.json` is generated: one row per `*_test.gd` (471 files [R]) with `{file, cases, system, disposition, target, reviewer}`. Disposition is `oracle:<pack>`, `ported:<test>`, `glue` or `dropped:<reason>`. A script proposes; the cluster architect confirms. **Start from the biggest groups: `unit/ui` 94, `unit/world` 72, `unit/session` 30, `unit/combat` 22** [R]. `glue` needs a one-line reason. CI fails on an unmapped file or a target that does not exist. Python and JS tests get the same treatment in a second table.
### 5.7 Agent operations
- **Roles:** 1 Tier-0 integrator (owns `Cargo.toml`, `sim-api`, lockfiles, locks, merges); 2–3 architects (contracts, reviews); `gemini-helium-xhigh` implementers.
- **Lane brief, always five parts:** folder owned; contract section; oracle IDs that must go green; files to read (via `gd_index.py`, never a whole file over 1,500 lines); the done command. A brief without oracle IDs is not issued.
- **Order inside a lane:** import the vectors and see them red, port, go green, delete dead helpers, report the numbers from `v2_check.py`.
- **Stuck rule:** two failed attempts on the same first divergence means stop and hand the `oracle_diff` line to the architect. Never widen a tolerance.
- **API changes:** a lane needing a new DTO sends a patch to Tier-0, who merges within the hour. `Command` and `QueryMap` are one file per domain, combined by macro, so lanes rarely meet.
- **Build pool:** 6 slots `v2/.targets/slot-{0..5}` with `CARGO_TARGET_DIR` set per worktree, 2 jobs each on this 16-thread, 64 GB machine [R]. `sccache` is optional: add it only if W0 measures a gain. Benchmarks take a lock and pause the other slots.
## 6. Execution map
### Wave 0a: spikes, 1 Tier-0 + 4 lanes
User rulings first (DEV-0001 to 0004), then the data fix and the neutral `step_hook` (§5.1), then tag `oracle-ref-v1`. S5 runs before the other spikes. `export_state_census.gd` is the first extractor, because every record struct depends on it.

| Spike | Pass condition | If it fails |
|---|---|---|
| **S1 Steam** | `napi-steam` on main: init, 1,000 pumps, forced panic in a callback survives, overlay opens with the default backend | Ship with overlay documented as limited; add the opt-in switch |
| **S2 Process** | Utility process + thread + port: 10,000 round trips, p99 < 2 ms for 4 KB and < 10 ms for 256 KB; cancel lands within one season; `process.crash()` in sim leaves the window alive | Thread in main; same `GameClient`, higher crash risk |
| **S3 Render** | 30 mount/unmount cycles at zero delta with `forceWebGL` under SwiftShader; 8,066 instances at 60 FPS on this PC | Take the `WebGLRenderer` fork and delete TSL |
| **S4 Wire and save** | ts-rs → bridge → JSON identical on native and wasm; **real Y200 save** decoded from TTDB v1, encoded as LZ4 msgpack, timed; bomb, truncation and depth fuzz give `Err` | Load over budget: decode tables on parallel threads (desktop), then ask the user to raise it |
| **S5 Primitives** | Rust RNG, sort and formatting match 100 % of vectors | Blocks everything. No Wave 1 without it |

Also: scaffold, `.gdignore`, `.gitattributes`, `v2_check.py`, hook, `AGENTS.md`, `code-map.json`.
### Wave 0b: oracle
3–4 extractor lanes, read-only archaeology lanes for 12 contracts (≤ 250 lines each): `core-data`, `character`, `dao`, `combat`, `economy`, `sects-ties`, `events-quests`, `agency`, `session`, `save`, `ui-shell`, `render-audio`. **Exit:** every action has a scenario; Godot compared with itself is clean; 20 of 20 mutants caught; 471 of 471 suites mapped; locks on; blind audit passes.
### Waves 1–5
| Wave | Rust lanes | Client lanes | Exit gate |
|---|---|---|---|
| **1 Spine** (1 + 3) | `core`, `data`, `api`, `state`, `save` (TTDB v1 + v2 envelope), minimal `session` and `bridge` | Electron, worker, `GameClient` + `ReplayClient`, shell skeleton, IME check | All data files round-trip; every census state loads with **zero unknown fields**; one command and one query work in Electron and the browser; native and wasm hashes equal; fast check < 15 s |
| **2 Rules** (4–6 + 4) | `character` ×2 (stats and cultivation; items and crafting), `dao`, `combat` ×2 (compile; solver), `text` | Map, HUD and outliner, Escape / hosts / tooltips, l10n, audio | Tiers E, F, C and D for combat; 1/2/16 threads identical; Dao counts and hashes; Escape table 40,960/40,960; map 60 FPS; holdout; audit |
| **3 World** (5–6 + 4) | `world` ×3 (S1–S6; economy and auctions; sects and ties), `events` ×2, `build_gen` and ratings | Fight P4a, Dao Do and Way, windows batch 1 (`character`, `inventory`, `sect`, `market`, `relationships`, `wiki`, `codex`, `quests`, `news`, `rankings`) | Every ticker step except S8.3 matches the 12 step dumps; ledger and tie property tests; P4a leak test; holdout; audit |
| **4 Whole game** (4 + 6) | `agency` ×2, `session` (all commands, god mode, meta), `query` completion, Godot user-save import | Remaining windows and overlays, Steam, packaging, web build | **Zero mocks.** All actions pass; 16-seed 800-season soak: 35/35 checks, gap < 1e-5; `ratings=off ≤ 2 s`, `compact ≤ 5 s`, `full ≤ 15 s` at the 6,000 stress budget, with the live 2,400 budget reported separately; Y200 save and load ≤ 100 ms each; headless RSS ≤ 300 MiB; import of real v3 saves; holdout; audit |
| **5 Ship** (3 + Tier-0) | Replace balance tools with `sim-cli`; performance polish | Full Playwright matrix (all kinds and overlays × 720p and 1080p × `en`, `vi`, plus `zh_CN` safety), Deck layout, accessibility | Real-GPU RSS ≤ 1,400 MiB after 30 cycles; Unikey and EVKey manual pass; Steam client smoke; three browsers; **user sign-off**; tag `legacy-godot-4.7.1-final` |

`agency` waits for Wave 4 because it reads nearly everything Wave 3 writes. Until then the ticker runs S8.3 as a **named stub**, and step vectors after it start from the Godot state *after* S8.3, so `S8_natal_sync`, `S8b` and `S10b`–`S11` can still be proven in Wave 3.

**P4b** ships after cutover through `FighterVisual`, once the art batch and D1–D8 are settled.

**One-writer items:** `Cargo.toml`, lockfiles, `sim-api`, `parity/**` sign-offs, `schemas/`, `.po` merges, benchmarks.
## 7. Risks this design accepts, and what is not proven
| Risk | Handling |
|---|---|
| Draw-order parity costs effort where Godot code is untidy | Per-step opt-out with a signed deviation and a tier D band. Expected users: agency scoring, prose picks |
| 15 library crates lengthen a cold build | Measured in W0. If a full workspace check exceeds 60 s, merge `sim-text` into `sim-query` only after moving prose composition behind a trait |
| v2 save files are larger (~7 MB against 4.8 MB) | Accepted for the speed. If Cloud quota matters, recompress on exit with `flate2` |
| Save timings come from static data, not a save | S4 re-measures before Wave 1 opens |
| `libm` differs from MinGW in the last bit | Discrete flips need a printed margin < 1e-12; more than 3 in the step dumps triggers a review of the math layer |
| Native Steam overlay on Electron | Unproven until S1 |
| Frontend rewrite is the largest line count: `src/ui/windows` alone is 117k lines [R] | `ReplayClient` lets UI lanes start in Wave 2 without waiting for the sim. This is the likeliest schedule risk |

**Not verified by me:** `napi` 3.18, `steamworks` 0.13.1 and Electron 45 building together; Three.js 0.188 leak behaviour; Unikey event sequences; whether every zstd frame Godot writes decodes in `ruzstd`. Each has a spike above. The crate pins marked "not yet compiled" in §1.2 need S1–S4.
