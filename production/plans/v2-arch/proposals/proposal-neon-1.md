# Wave 0 (0a + 0b) & Wave 1 Implementation Blueprint — Rust + Electron v2

> **Authority & Live-Repo Corrections Verified Before Spec:**
> 1. **`map_window_router.gd` Action Count = `164` (`107` `_ACT_*` table + `57` custom `match action:` arms):** [map_window_router.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd#L10-L120) defines `107` table-driven actions and [map_window_router.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd#L669-L839) defines `57` custom arms (`breakthrough`, `set_slot`, `buy_bulk`, `sell_bulk`, `commit_barter`, `harvest`, `open_abode`, `allocate_dao_do_plan`, `enter_observer_mode`, `observer_set_watch`, etc.). Wave 0b oracle & Wave 1 `RouterActionKind` cover **all `164`**.
> 2. **623-Node Way 100× Bug = 7 Share-Expecting Mod Keys (`667` records):** Live inspection of [fight_engine.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/fight_engine.hpp#L3878) + [pack_common.hpp](file:///C:/Users/xphuo/IdeaProjects/my-game/native/fight_core/src/pack_common.hpp#L367) + [combat_effects.json](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/combat_effects.json#L113158-L113179) confirms exact engine keys: `dmg_more` (`402` records, L3878/L3334), `regen` (`94`, L1695), `hregen` (`54`, L1708), `bypass` (`51`, `MK_BYPASS`), `stack_more` (`34`, L1002), `basic_coef` (`23`, L3370), `shield_hold` (`9`, L541).
> 3. **WASM `zstd` Safety:** `zstd` 0.14.6 binds C `zstd-sys` and will break `wasm32-unknown-unknown`. Gate `zstd` strictly to `cfg(not(target_arch = "wasm32"))` and pair with pure-Rust `ruzstd = "0.9.1"` (read) + `flate2` `rust_backend` (gzip/Web envelope).
> 4. **All versions below are live-verified** against `rustc 1.100.1`, crates.io, and npm as of `2026-12-23`.

---

## 1. Exact `v2/` Workspace & Crate Manifest Spec (Wave 0a)

### 1.1 Repo Guards (Create/Edit First in Wave 0a)

- Create empty file `v2/.gdignore` (prevents Godot 4.7.1 resource scan).
- Append to [.gitattributes](file:///C:/Users/xphuo/IdeaProjects/my-game/.gitattributes#L1-L62):
```gitattributes
# v2 Rust + Electron + Web workspace (LF text; binary artifacts -text)
v2/** text eol=lf
v2/**/*.node -text !eol
v2/**/*.dll -text !eol
v2/**/*.so -text !eol
v2/**/*.dylib -text !eol
v2/**/*.wasm -text !eol
v2/**/*.png -text !eol
v2/**/*.webp -text !eol
v2/**/*.zst -text !eol
```

### 1.2 Root Rust Workspace (`v2/Cargo.toml`)

12 production crates + `sim-oracle-tests` = **13 workspace members**. `desktop-napi` is **excluded** from the workspace so `cargo check --workspace --target wasm32-unknown-unknown` never compiles `napi-rs` or `steamworks-rs`.

```toml
[workspace]
resolver = "3"
members = [
    "crates/sim-core",
    "crates/sim-data",
    "crates/sim-api",
    "crates/sim-state",
    "crates/sim-character",
    "crates/sim-dao",
    "crates/sim-combat",
    "crates/sim-world",
    "crates/sim-events",
    "crates/sim-session",
    "crates/sim-bridge",
    "crates/sim-cli",
    "crates/sim-oracle-tests",
]
exclude = ["desktop-napi"]

[workspace.package]
edition = "2024"
rust-version = "1.95"
version = "0.1.0"
license = "UNLICENSED"
publish = false

[workspace.dependencies]
# Internal acyclic DAG crates
sim-core      = { path = "crates/sim-core" }
sim-data      = { path = "crates/sim-data" }
sim-api       = { path = "crates/sim-api" }
sim-state     = { path = "crates/sim-state" }
sim-character = { path = "crates/sim-character" }
sim-dao       = { path = "crates/sim-dao" }
sim-combat    = { path = "crates/sim-combat" }
sim-world     = { path = "crates/sim-world" }
sim-events    = { path = "crates/sim-events" }
sim-session   = { path = "crates/sim-session" }
sim-bridge    = { path = "crates/sim-bridge" }

# Core serialization, determinism, containers, math
serde         = { version = "=1.0.230", features = ["derive"] }
serde_json    = { version = "=1.0.157", features = ["preserve_order"] }
rmp-serde     = "=1.3.1"
zstd          = "=0.14.6"
ruzstd        = "=0.9.1"
flate2        = { version = "=1.1.11", default-features = false, features = ["rust_backend"] }
indexmap      = { version = "=2.15.0", features = ["serde"] }
slotmap       = { version = "=1.1.1", features = ["serde"] }
bytemuck      = { version = "=1.25.2", features = ["derive", "must_cast"] }
libm          = "=0.2.16"
rayon         = "=1.12.0"
thiserror     = "=2.0.24"
sha2          = "=0.11.3"
serde_path_to_error = "=0.1.20"

# Bridge, schema, WASM, CLI, testing
ts-rs         = { version = "=12.0.1", features = ["indexmap-impl", "serde-json-impl", "no-serde-warnings"] }
schemars      = { version = "=1.2.3", features = ["indexmap2", "preserve_order", "raw_value"] }
wasm-bindgen  = "=0.2.130"
serde-wasm-bindgen = "=0.6.5"
clap          = { version = "=4.6.10", features = ["derive"] }
proptest      = "=1.12.0"

[workspace.lints.rust]
unsafe_code = "forbid"
missing_docs = "warn"
unreachable_pub = "warn"
unused_must_use = "deny"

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
indexing_slicing = "warn"
large_enum_variant = "warn"

[profile.dev]
debug = "line-tables-only"

[profile.dev.package."*"]
opt-level = 2

[profile.release]
opt-level = 3
lto = "thin"
codegen-units = 1
```

**Strict Acyclic Crate Feature & Dependency Rules:**
- Every member crate adds `[lints] workspace = true`.
- `sim-core`..`sim-session` and `sim-cli` inherit `unsafe_code = "forbid"`. (`sim-bridge` also keeps `unsafe_code = "forbid"` — `bytemuck::derive` + `wasm-bindgen` require zero manual `unsafe`.)
- `sim-combat`, `sim-world`, `sim-session`, `sim-cli` define:
  ```toml
  [features]
  default = []
  parallel = ["dep:rayon"] # sim-world/sim-session forward to sim-combat/parallel
  ```
- `sim-core` & `sim-session` gate `zstd` strictly to native:
  ```toml
  [target.'cfg(not(target_arch = "wasm32"))'.dependencies]
  zstd.workspace = true

  [dependencies]
  ruzstd.workspace = true
  flate2.workspace = true
  ```
- `sim-bridge` gates WASM bindings behind `[features] wasm = ["dep:wasm-bindgen", "dep:serde-wasm-bindgen"]` and `crate-type = ["cdylib", "rlib"]` so `sim-cli`/`desktop-napi` link `rlib` while `wasm-pack` emits `cdylib`.
- Test-only `unwrap`/`expect`/`panic`: add `#![cfg_attr(test, allow(clippy::unwrap_used, clippy::expect_used, clippy::panic))]` only inside `#[cfg(test)] mod tests` and `crates/sim-oracle-tests/src/lib.rs`.

### 1.3 Edge Native Addon (`v2/desktop-napi/Cargo.toml` & `v2/desktop-napi/.cargo/config.toml`)

```toml
# v2/desktop-napi/Cargo.toml
[package]
name = "desktop-napi"
version = "0.1.0"
edition = "2024"
rust-version = "1.95"
publish = false

[lib]
crate-type = ["cdylib"]

[dependencies]
sim-api     = { path = "../crates/sim-api" }
sim-bridge  = { path = "../crates/sim-bridge" }
sim-session = { path = "../crates/sim-session", features = ["parallel"] }
sim-data    = { path = "../crates/sim-data" }
sim-core    = { path = "../crates/sim-core" }
serde_json  = { version = "=1.0.157", features = ["preserve_order"] }
napi        = { version = "=3.18.0", default-features = false, features = ["napi9", "dyn-symbols", "serde-json", "async"] }
napi-derive = "=3.9.0"
steamworks  = "=0.13.1"

[build-dependencies]
napi-build = "=2.8.0"

[profile.release-node]
inherits = "release"
opt-level = 3
lto = "thin"
codegen-units = 1
panic = "unwind"
strip = "symbols"
```

```toml
# v2/desktop-napi/.cargo/config.toml
[target.x86_64-pc-windows-msvc]
linker = "lld-link"
rustflags = ["-C", "target-feature=+crt-static"]

[target.x86_64-unknown-linux-gnu]
rustflags = ["-C", "link-arg=-fuse-ld=lld", "-C", "link-arg=-Wl,-rpath,$ORIGIN"]
```

*(Note: `desktop-napi` uses `panic = "unwind"` so `std::panic::catch_unwind` works around every `steamworks` `extern "C"` callback and N-API boundary; Linux release builds run via `napi build --release --use-napi-cross` / `cargo-zigbuild` targeting `glibc 2.17`.)*

### 1.4 Determinism `v2/clippy.toml` & `v2/.cargo/config.toml`

> **Trap Guard:** Clippy loads only the nearest `clippy.toml` (no inheritance/merging). Put the global determinism ban in `v2/clippy.toml` and enforce `std::fs` bans on pure crates (`sim-core`, `sim-api`, `sim-state`, `sim-character`, `sim-dao`, `sim-combat`, `sim-world`, `sim-events`) in `v2/tools/v2_check.py`.

```toml
# v2/clippy.toml
msrv = "1.95"
cognitive-complexity-threshold = 30
too-many-lines-threshold = 120

disallowed-types = [
    { path = "std::collections::HashMap", reason = "Non-deterministic iteration order; use indexmap::IndexMap or std::collections::BTreeMap" },
    { path = "std::collections::HashSet", reason = "Non-deterministic iteration order; use indexmap::IndexSet or std::collections::BTreeSet" },
    { path = "std::rc::Rc", reason = "Use arena IDs or Arc<GameData>" },
    { path = "std::cell::RefCell", reason = "Use WorldDB disjoint field borrows + MutationBatch" },
]

disallowed-methods = [
    { path = "std::time::SystemTime::now", reason = "Non-deterministic wall clock forbidden in sim crates" },
    { path = "std::time::Instant::now", reason = "Wall-clock budgets forbidden in sim crates" },
    { path = "f64::sin",   reason = "Use pure-Rust libm::sin for native/wasm32 bit-parity" },
    { path = "f64::cos",   reason = "Use pure-Rust libm::cos for native/wasm32 bit-parity" },
    { path = "f64::tan",   reason = "Use pure-Rust libm::tan for native/wasm32 bit-parity" },
    { path = "f64::asin",  reason = "Use pure-Rust libm::asin" },
    { path = "f64::acos",  reason = "Use pure-Rust libm::acos" },
    { path = "f64::atan",  reason = "Use pure-Rust libm::atan" },
    { path = "f64::atan2", reason = "Use pure-Rust libm::atan2" },
    { path = "f64::exp",   reason = "Use pure-Rust libm::exp" },
    { path = "f64::exp2",  reason = "Use pure-Rust libm::exp2" },
    { path = "f64::ln",    reason = "Use pure-Rust libm::log" },
    { path = "f64::log2",  reason = "Use pure-Rust libm::log2" },
    { path = "f64::log10", reason = "Use pure-Rust libm::log10" },
    { path = "f64::powf",  reason = "Use pure-Rust libm::pow" },
    { path = "f64::hypot", reason = "Use pure-Rust libm::hypot" },
    { path = "f64::cbrt",  reason = "Use pure-Rust libm::cbrt" },
    { path = "f32::sin",   reason = "Use pure-Rust libm::sinf" },
    { path = "f32::cos",   reason = "Use pure-Rust libm::cosf" },
    { path = "f32::tan",   reason = "Use pure-Rust libm::tanf" },
    { path = "f32::exp",   reason = "Use pure-Rust libm::expf" },
    { path = "f32::ln",    reason = "Use pure-Rust libm::logf" },
    { path = "f32::powf",  reason = "Use pure-Rust libm::powf" },
]
```

```toml
# v2/.cargo/config.toml
[target.x86_64-pc-windows-msvc]
linker = "lld-link"

[target.x86_64-unknown-linux-gnu]
rustflags = ["-C", "link-arg=-fuse-ld=lld"]

[target.wasm32-unknown-unknown]
linker = "rust-lld"

[env]
TS_RS_EXPORT_DIR = { value = "packages/bridge-types/src/generated", relative = true }

[alias]
check-wasm = "check --target wasm32-unknown-unknown -p sim-bridge --features wasm"
export-ts  = "test -p sim-bridge --lib export_bindings"
```

*(Pool scripts set `CARGO_TARGET_DIR=v2/.targets/slot-<0..5>`, `CARGO_BUILD_JOBS=2`, and `RUSTC_WRAPPER=sccache` via environment so developers without `sccache` aren't blocked by a hardcoded wrapper.)*

### 1.5 `v2/pnpm-workspace.yaml` & Pinned JS/TS Packages

```yaml
# v2/pnpm-workspace.yaml
packages:
  - "apps/*"
  - "packages/*"
```

**Root `v2/package.json`:**
```json
{
  "name": "ttd-v2-monorepo",
  "private": true,
  "type": "module",
  "packageManager": "pnpm@10.34.10",
  "engines": { "node": ">=22.19.0" },
  "scripts": {
    "typecheck": "pnpm -r run typecheck",
    "lint": "eslint apps packages",
    "test:unit": "pnpm -r run test:unit",
    "test:e2e": "pnpm --filter @ttd/web run test:e2e",
    "build:web": "pnpm --filter @ttd/web run build",
    "build:desktop": "pnpm --filter @ttd/desktop run build"
  },
  "devDependencies": {
    "@playwright/test": "1.66.1",
    "eslint": "10.17.0",
    "typescript": "7.1.2",
    "typescript-eslint": "8.77.0",
    "vitest": "5.1.2"
  }
}
```

| Package | Name | Exact Pinned Deps | Role |
|---|---|---|---|
| `v2/packages/bridge-types/package.json` | `@ttd/bridge-types` | Zero runtime deps; exports `./src/index.ts` (re-exporting `./generated/*.ts` + `FRAME_LAYOUT` + typed `GameClient` interface) | Sole TS DTO truth generated by `ts-rs` v12 |
| `v2/apps/web/package.json` | `@ttd/web` | `deps`: `react@19.3.1`, `react-dom@19.3.1`, `three@0.188.0`, `@ttd/bridge-types@workspace:*`; `devDeps`: `@types/react@19.3.4`, `@types/react-dom@19.3.0`, `@types/three@0.188.0`, `vite@8.4.5`, `@vitejs/plugin-react@6.4.0`, `@playwright/test@1.66.1`, `vitest@5.1.2` | Strict React HUD + imperative `SceneRenderer` + Web Audio 5-bus + WASM Worker client |
| `v2/apps/desktop/package.json` | `@ttd/desktop` | `deps`: `@ttd/bridge-types@workspace:*`; `devDeps`: `electron@45.8.2`, `@napi-rs/cli@3.13.0`, `vite@8.4.5`, `vitest@5.1.2` | Electron main/preload, main-thread Steam actor, `MessageChannelMain`, `desktop-napi` loader |

**Mandatory `v2/tsconfig.base.json` Strict Flags:**
`"strict": true`, `"noUncheckedIndexedAccess": true`, `"exactOptionalPropertyTypes": true`, `"noImplicitOverride": true`, `"verbatimModuleSyntax": true`, `"isolatedModules": true`, `"moduleResolution": "bundler"`, `"target": "ES2023"`.

**Mandatory `v2/eslint.config.mjs` Structural Bans (LOCKED in Wave 0b):**
1. Ban `ipcRenderer.sendSync` everywhere (`no-restricted-properties`).
2. Ban `SharedArrayBuffer` inside `apps/desktop/**` (`no-restricted-globals`).
3. Ban `three` / `three/*` imports inside `apps/web/src/ui/**` (`no-restricted-imports`) — UI mounts only a `ref` into `apps/web/src/render/`.
4. Ban `Buffer.from` external/unsafe aliases and direct `window.require` in `apps/web/**`.

### 1.6 Exact 4 Wave 0a Risk-Killer Spike Acceptance Tests

| Spike | Target Path & Run Command | Exact Executable Pass/Fail Assertions |
|---|---|---|
| **S1 — Main-Thread Steam + `catch_unwind`** | `v2/desktop-napi/tests/spike_steam.mjs` (`pnpm --filter @ttd/desktop run spike:steam`) | (1) Builds `desktop-napi` with `--profile release-node`; (2) loads `.node` on Electron main thread *before* `app.whenReady()`; (3) invokes `steamInitDryRun()` returning structured `{ initialized: false, reason: "no_steam_client" }` (or `true` when Steam runs) with **0 crash/abort**; (4) invokes `spikeTriggerPanicInCallback()` proving `catch_unwind` converts a panic inside a simulated `extern "C"` callback into a JS `Error` without aborting Electron; (5) asserts release packaging config excludes `steam_appid.txt` and defaults `--in-process-gpu` to **OFF** (opt-in flag only). |
| **S2 — `MessageChannelMain` + `bytemuck` 10k Roundtrip** | `v2/apps/desktop/tests/spike_messageport.mjs` (`pnpm --filter @ttd/desktop run spike:port`) | (1) Electron main creates `new MessageChannelMain()`, transfers `port1` to renderer via `webContents.postMessage('sim:frame-port', null, [port1])`; (2) dedicated Rust `std::thread` packs `10,000` sequential `FrameHeader + 256×MapEntityInstance` `bytemuck` buffers (`8,224` B each) and transfers owned `ArrayBuffer`s across `port2 -> port1`; (3) renderer verifies via exported `FRAME_LAYOUT` DataView offsets: `0` magic/seq/checksum mismatches, p99 transfer+decode `< 1.0 ms`, `0` `sendSync`, `0` `Buffer::from_external`, `0` `SharedArrayBuffer`. |
| **S3 — Playwright SwiftShader + `WebGPURenderer` Leak / Fallback** | `v2/apps/web/tests/e2e/spike_renderer.spec.ts` (`pnpm --filter @ttd/web exec playwright test spike_renderer.spec.ts`) | Launches Chromium with `--headless=new` + `--enable-unsafe-swiftshader`. Tests `SceneRenderer` using Three.js `0.188.0` `WebGPURenderer` (WebGL2-compat TSL node material, zero compute shaders) AND `WebGLRenderer` 1-file fallback: (1) renders `512` instanced quads + TSL glow, captures pixel readback asserting non-zero luminance; (2) executes **30 consecutive mount -> render 5 frames -> `dispose()` -> unmount cycles**; (3) via CDP `HeapProfiler.takeHeapSnapshot` + `renderer.info.memory`, asserts **`geometries_delta == 0`**, **`textures_delta == 0`**, **`RenderObject_retained_delta == 0`**. If `WebGPURenderer` leaks under `0.188.0`, records decision to activate `WebGLRenderer` fallback behind `SceneRenderer` immediately. |
| **S4 — `ts-rs` v12 + WASM JSON + Bounded `rmp-serde`/`zstd`** | `v2/crates/sim-bridge/tests/spike_bridge_and_save.rs` + `v2/apps/web/tests/unit/spike_wasm.test.ts` | (1) `cargo export-ts` writes `v2/packages/bridge-types/src/generated/*.ts` and `tsc --noEmit` passes (`0` `Tsify` attributes anywhere); (2) `wasm-pack build --target web` produces working WASM module; `FrontendBlock` + `Breakdown` + `Command`/`QueryResponse` (with `Option`, `IndexMap`, `i64`/`u64` wire strings/numbers) roundtrip bit-identically between native `serde_json` and WASM `dispatch_json`; (3) adversarial save test feeds 4 hostile payloads to `SaveEnvelope::decode`: (a) 10 KB zstd bomb decompressing to `> 256 MiB`, (b) 1,500-deep nested MsgPack array (`> 1024`), (c) MsgPack array header claiming `u32::MAX` elements in 16 bytes, (d) truncated/corrupt bytes — **all 4 return `Err(SimError::Save*)` with `0` panics and `< 64 MiB` peak RSS delta**. |

---

## 2. Exact Wave 0b Oracle Extractor & Mutation Test Spec

### 2.1 Locked Deviations Manifest (`v2/crates/sim-oracle-tests/oracle_deviations.json`)

Schema version `1`. Every deviation requires `status == "approved"`, non-empty `signed_by` + `signed_date`, exact `scope`, and machine-checkable `oracle_mode` (`"fix_in_rust"` | `"match_godot"`). Any unapproved entry or unlisted mismatch fails `oracle_diff.py`.

```json
{
  "schema_version": 1,
  "oracle_ref_tag": "oracle-ref-v1",
  "signed_by": "user",
  "signed_date": "2026-12-23",
  "deviations": [
    {
      "id": "DEV-001",
      "status": "approved",
      "oracle_mode": "fix_in_rust",
      "category": "combat_way_modifier_scale",
      "summary": "Fix 623-node Way percentage-as-share 100x modifier bug across 7 share-expecting engine keys",
      "legacy_refs": [
        "native/fight_core/src/fight_engine.hpp:3878",
        "native/fight_core/src/fight_engine.hpp:3334",
        "native/fight_core/src/fight_engine.hpp:1695",
        "native/fight_core/src/fight_engine.hpp:1708",
        "native/fight_core/src/fight_engine.hpp:1002",
        "native/fight_core/src/fight_engine.hpp:3370",
        "native/fight_core/src/fight_engine.hpp:541",
        "native/fight_core/src/pack_common.hpp:367",
        "assets/data/combat_effects.json:113158"
      ],
      "affected_mod_keys": ["dmg_more", "regen", "hregen", "bypass", "stack_more", "basic_coef", "shield_hold"],
      "rust_rule": "Normalize Way percentage-point entries (|v| > 1.0 on the 7 share keys) by dividing by 100.0 at compile time (or rejecting unnormalized authored values via validator) so +8% -> 0.08 (x1.08), never x9.0; -12% -> -0.12 (x0.88), never negative damage.",
      "affected_fixtures": ["t23_movements_exact"],
      "affected_way_probes_filter": {
        "hosts_contains": "dao",
        "mod_key_in": ["dmg_more", "regen", "hregen", "bypass", "stack_more", "basic_coef", "shield_hold"],
        "abs_value_gt": 1.0
      },
      "verification_rule": "Rust must pass re-computed share-fixed expected output (e.g. t23_movements_exact dmg_more=20 -> 0.20, x1.20 not x21.0) AND prove strictly positive finite damage on all 623 affected Way nodes."
    },
    {
      "id": "DEV-002",
      "status": "approved",
      "oracle_mode": "match_godot",
      "category": "quad_audit_item_2_unpassed_life_stats_and_season_way_effects",
      "summary": "Keep 36 Way effects reading unpassed life stats and 15 season-reading Way effects at frozen-Godot parity until post-cutover.",
      "legacy_refs": [
        "src/gameplay/combat/fight/fighter_compiler_fast.gd:676",
        "production/plans/gameplay-fun-fatigue-quad-audit-2026-12-23.md#item-2"
      ],
      "verification_rule": "Exact match to frozen oracle-ref-v1 outputs (default zero/fallback reads preserved)."
    },
    {
      "id": "DEV-003",
      "status": "approved",
      "oracle_mode": "match_godot",
      "category": "quad_audit_item_3_way_capstone_closes_unenforced",
      "summary": "Keep 105+ Way capstones unencoded closes stat losses and unenforced life restrictions at frozen-Godot parity until post-cutover.",
      "legacy_refs": [
        "src/gameplay/sects/sect_members.gd:652",
        "src/gameplay/session/game_session.gd:1675",
        "production/plans/gameplay-fun-fatigue-quad-audit-2026-12-23.md#item-3"
      ],
      "verification_rule": "Exact match to frozen oracle-ref-v1 outputs."
    },
    {
      "id": "DEV-004",
      "status": "approved",
      "oracle_mode": "match_godot",
      "category": "quad_audit_item_4_not_run_way_notables",
      "summary": "Keep all 633 not_run:true combat_effects entries (incl. 624-625 Way notables) as verified no-op skips matching frozen Godot until post-cutover.",
      "legacy_refs": [
        "assets/data/combat_effects.json",
        "production/plans/gameplay-fun-fatigue-quad-audit-2026-12-23.md#item-4"
      ],
      "expected_not_run_count": 633,
      "verification_rule": "Every not_run:true effect MUST produce exact 0.0 delta vs baseline fight and 0 compile errors."
    }
  ]
}
```

### 2.2 `tools/qa/export_data_summary.py`

- **CLI:** `python -I tools/qa/export_data_summary.py --data-dir assets/data --out <path/data_summary.json>`
- **Hard Rules:**
  1. Walk `assets/data/*.json` (88 active), `assets/data/l10n/{en,vi,zh_CN}/*.json` (`53 + 53 + 41 = 147`), `assets/data/archive/*.json` (`1`) — fail if any category count mismatches unless `--allow-count-drift` (banned in CI).
  2. Parse **every** JSON with `json.loads(text, object_pairs_hook=_reject_dup_keys)` — raises hard error naming `(file, json_path, duplicate_key)` on any duplicate object key.
  3. Enforce `schema_version` (`int >= 1`) on all 88 active files + exact special version keys (`provinces.json: provinces_version`, `world_history.json: world_data_version`, `cast_ratings.json: world_data_version & world_history_version`, `world_continent.json: map_version`, `combat_rankings.json: data_version`, `dynamic_ages/npc_agency/npc_emergent_arcs: version`).
  4. Invoke [check_data_refs.py](file:///C:/Users/xphuo/IdeaProjects/my-game/tools/qa/check_data_refs.py) in-process and record `data_refs_pass: bool` + `total_checked_ids: int`.
- **Output Schema (`data_summary.json`):**
```json
{
  "schema_version": 1,
  "stamp": { "git_head": "<sha40>", "git_write_tree": "<sha40>", "assets_data_merkle_sha256": "<sha64>" },
  "counts": { "active": 88, "l10n": { "en": 53, "vi": 53, "zh_CN": 41, "total": 147 }, "archive": 1, "total_json": 236 },
  "duplicate_key_errors": [],
  "data_refs": { "pass": true, "checked_ids": 126669, "errors": [] },
  "domain_invariants": {
    "dao_do_nodes": 8066, "dao_do_edges": 8933, "dao_do_effect_nodes": 70,
    "dao_ways": 301, "dao_way_nodes": 44599, "dao_way_edges": 60251,
    "combat_effects_total": 6051, "combat_effects_runnable": 5418, "combat_effects_not_run": 633, "combat_effects_approx": 268,
    "combat_trigger_action_pairs": 379,
    "provinces_count": 705, "stories_count": 342, "events_count": 1112,
    "world_history_people": 2014, "world_history_sects": 50, "world_history_ties": 2517, "world_history_cast_builds": 1851
  },
  "files": {
    "<rel_path_lf>": {
      "bucket": "active | l10n | archive",
      "byte_len": 12345,
      "raw_sha256": "<sha64>",
      "canonical_json_sha256": "<sha64>",
      "schema_version": 1,
      "extra_versions": {},
      "top_level_keys": ["..."],
      "collection_counts": { "<key>": 123 }
    }
  }
}
```

### 2.3 `tools/qa/export_formula_combat_oracle.gd`

- **CLI:** `TTD_DISABLE_DATA_CACHE=1 godot --headless --path . --script res://tools/qa/export_formula_combat_oracle.gd -- --out <dir> --seed 11` (always isolated temp `user://`).
- **Outputs (4 JSON files under `<dir>/combat_oracle/`):**
  1. `manifest.json`: `{ schema_version, stamp: { git_head, fight_core_dll_sha256, world_core_dll_sha256, assets_data_merkle_sha256 }, counts }`.
  2. `tier1_exact_traces.json`:
     - Reuses all **62** fixtures listed in [combat_parity_test.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/tests/parity/combat_parity_test.gd#L15-L34) (`49` exact + `13` chancy run in `Order.FIXED` for deterministic snapshot) + `tests/parity/compile/compile_cases.json`.
     - Per fixture: `{ name, mode: "exact" | "compile", seed, order: "FIXED", setup, fighter_a, fighter_b, t_ms, win, a_end: { hp, qi, hp_max, qi_base, dealt, spent, fat, healed, ward_paid, fired, down }, b_end: { ... }, rows: [[t_ms, side, kind, id, ...]], trace_sha256 }`.
  3. `tier2_causal_matrix.json`:
     - **`dao_do_effects` (`70` entries):** every node in `dao_do_map.json` carrying an effect (`70` nodes). Runs mirror canonical fighter `baseline` vs `baseline + node_effect` with `Order.FIXED`, `seed = 1000 + node_id`, `log_enabled = true`. Emits `{ node_id, effect_id, seed, baseline_end, with_effect_end, delta: { t_ms, hp_a, hp_b, dealt_a, dealt_b, healed_a, ward_paid_a, log_rows_added }, fired_verbs }`.
     - **`trigger_action_pairs` (`379` entries):** deterministic first canonical `(on, verb)` representative sorted by `(on, verb, effect_id)` from `combat_effects.json` runnable `records[]`. Synthesizes minimal fighter pair triggering `on` (pre-mapped harness per trigger: `always`, `art_fired`, `hit`, `crit`, `on_kill`, `ward_break`, `low_hp`, `status_applied`, etc.) under `Order.FIXED`. Emits `{ on, verb, effect_id, record_id, deviation_id: "DEV-001" | null, setup, fighter_a, fighter_b, baseline_end, with_effect_end, delta, trace_rows }`.
     - **`not_run_skips` (`633` entries):** every `not_run: true` effect in `combat_effects.json`. Compiles + runs `baseline` vs `with_not_run` under `Order.FIXED`; asserts `compile_errors == []`, `delta_all_zero == true`, `rows_identical == true`.
     - **`edge_probes`:** explicit vectors for (a) `extra_elements >= 0.15` conversion boundary (`0.1499` vs `0.1500` vs `0.1501`), (b) `settle_talismans` draw/consumption order, (c) `defeat_check` all 4 phases (lethal HP, soul collapse, stalemate/timeout, escape/bound), (d) pure `Breakdown` formula vectors (breakthrough odds, alchemy yield, refinery fee, market price, `StatSheet` layer stack).
  4. `tier3_rng_batches.json`:
     - All `13` chancy fixtures × `1,000` seeds (`seed_start..seed_start+999`, `Order.COIN`) + `2` ranking rating calibration sweeps (`budget = 2400` live + `budget = 6000` stress, `stride = 4`, `panel_share = 0.65`).
     - Emits per fixture: `{ name, n_seeds: 1000, win_a_count, win_b_count, draw_count, win_rate_a, wilson_95_ci: [lo, hi], t_ms_mean, t_ms_quantiles_p05_p95: [19 floats], hp_a_end_quantiles: [19 floats], t_ms_sorted_subsample_200: [int] }`.

### 2.4 `tools/qa/export_oracle.gd` (164 UI Actions + `soak_envelope.json`)

- **CLI:** `TTD_DISABLE_DATA_CACHE=1 godot --headless --path . --script res://tools/qa/export_oracle.gd -- --out <dir> --seed 11`
- **Direct Driver Only:** Instantiates `GameData` -> `GameSession` -> `GameQuery` -> `MoneyLedger` directly (zero `terminal_app.gd`, zero `crawl_ui.gd` PNG hacks).
- **Single-Step Transition Vectors (`action_transitions.json`):**
  - Covers **all `164` allowlisted actions** in [map_window_router.gd](file:///C:/Users/xphuo/IdeaProjects/my-game/src/ui/greybox/map_window_router.gd#L10-L839) (`107` `_ACT_*` + `57` `match action:`) PLUS `advance_season`, `travel_to`, `interact`, `set_frontend_block`, `god_mode_decree` (25 decrees).
  - Pre-builds `6` deterministic fixture world states (`fresh_mortal`, `sect_member_rich`, `auction_live`, `abode_with_herbs_beasts`, `tribulation_ready`, `observer_sandbox`) so every action executes at least 1 **valid accepted** vector AND 1 **guard/refusal** vector!
  - Schema per vector:
    ```json
    {
      "vector_id": "act_042_buy_bulk_ok",
      "fixture_state": "sect_member_rich",
      "action": "buy_bulk",
      "args": ["m_0", "herb_fire_1", 3],
      "pre": { "clock": { "year": 1200, "season": 0 }, "player_stones": 500, "world_money_m": 1234567.5, "money_gap_abs": 0.0, "state_hash": "<sha64>" },
      "result": { "ok": true, "code": "", "payload": {} },
      "post": { "clock": { "year": 1200, "season": 0 }, "player_stones": 470, "world_money_m": 1234597.5, "money_gap_abs": 0.0, "state_hash": "<sha64>" },
      "delta": { "player_stones": -30, "items_added": ["..."], "items_removed": [], "events_logged": 0, "frontend_block_unchanged": true },
      "invariants": { "money_conserved": true, "non_negative_purses": true, "frontend_isolated": true }
    }
    ```
- **`soak_envelope.json` (35-Check Canonical Wrapper):**
  - Seeds envelopes from tracked [cycle15-reports](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/grand-sim-v2/cycle15-reports/cycle15-final-gate-2026-12-23.md) (`20` observer + `1` mortal + `4` god-rollback) PLUS `1` fresh uncontended `AC-OG-25` run (`ratings=on`, both `budget=2400` and `budget=6000`).
  - **Exact 35 Canonical Soak Checks in `soak_envelope.json`:**
    1. `money_gap_max_abs <= 1e-5` (and `money_gap_gt_1e5_seasons == 0`)
    2. `reloaded_vs_reloaded_bit_identical == true` (`r2r`)
    3. `save_reload_continue_bit_identical == true` (`lvr` on observer runs; mortal `session_meta` tracked explicitly)
    4. `pass_pool_cover_ge_2s == true`
    5. `kd_checkpoints_all_in_band_198_242 == true`
    6. `living_ht.pass_ht_turnover_ge_2 == true` (std 6 seeds)
    7. `living_population_min >= 4980` (accepting documented `~4990` baseline dips per ADR-0014)
    8. `ac_na_07_bootstrap_count == 60` (`p5 >= 60`, `max <= 80`, `family_share <= 0.25`)
    9. `ac_na_19.pass_distinct_kinds_ge_6 == true` (`p50 >= 6.0`)
    10. `phase1_gates.pass_memories_ge_6 == true`
    11. `phase1_gates.pass_all_cast_pacing == true`
    12. `phase1_gates.pass_watched_cast_pacing == true` (`wmax <= 25y`)
    13. `phase1_gates.pass_arc_timeout_lt_10pct == true`
    14. `phase1_gates.pass_prose_en == true`
    15. `phase1_gates.prose_en.pass_entropy_ge_0_85 == true`
    16. `phase1_gates.prose_en.pass_exact_dup_le_0_015 == true`
    17. `phase1_gates.prose_en.pass_top10_stem_le_0_08 == true`
    18. `phase1_gates.pass_prose_vi == true`
    19. `phase1_gates.prose_vi.pass_entropy_ge_0_85 == true`
    20. `phase1_gates.prose_vi.pass_exact_dup_le_0_015 == true`
    21. `phase1_gates.prose_vi.pass_top10_stem_le_0_08 == true`
    22. `phase2_gates.pass_all_phase2_gates == true`
    23. `phase2_gates.pass_annual_series_gz_lt_25600 == true`
    24. `phase2_gates.pass_dynamic_eras_cadence == true`
    25. `phase2_gates.pass_dynamic_eras_distinct_ge_3 == true`
    26. `phase2_gates.pass_dynamic_eras_ge_3 == true`
    27. `phase2_gates.pass_dynamic_eras_post_1350_ge_1 == true`
    28. `phase2_gates.pass_great_power_shifts_ge_2 == true`
    29. `phase2_gates.pass_great_sect_cap_le_9 == true`
    30. `phase2_gates.pass_permanent_ruins_ge_2 == true`
    31. `biography_relationship_integrity.pass_zero_relationship_violations == true` (8-col `ov/dup/sd/swd/swsp/rem/swk/mdk`)
    32. `semantic_ledger_audit.pass_zero_violations == true` (`shat_t6 == 0`, `dup_ruin == 0`, `bio_vi == 0`)
    33. `headlines_audit.pass_macro_floor && pass_war_decl_repeat_le_1`
    34. `ac_og_25.pass_overlap_ge_42 && pass_contender_le_2_strides` (fresh `ratings=on` run)
    35. `ac_og_30_bands.{0,4,16}.pass_band` + `save_sizes_summary.pass_all_checkpoints_utf8_le_45mib && pass_load_le_2s` (v2 tightens save/load to `<= 100 ms` at Gate 2)

### 2.5 `v2/tools/oracle_diff.py`

- **CLI:** `python -I v2/tools/oracle_diff.py --oracle-dir <oracle_dir> --candidate-dir <rust_out_dir> --deviations v2/crates/sim-oracle-tests/oracle_deviations.json --mode <data|combat|actions|soak|all> [--json-out <report.json>]`
- **Hard Guard (Exit `2` before diffing if any fails):**
  1. Verify `oracle_dir/manifest.json` `git_head == git rev-parse oracle-ref-v1` (unless `--self-baseline-check`).
  2. Verify live `assets/data` Merkle SHA-256 == `manifest.stamp.assets_data_merkle_sha256`.
  3. Whenever invoking Godot for fresh-seed holdout generation (`--fresh-holdout-seed <N>`): verify `fight_core`/`world_core` DLL SHA-256 match `manifest.stamp`, force `env["TTD_DISABLE_DATA_CACHE"] = "1"`, pass isolated temp `--user-data-dir`.
  4. Verify `oracle_deviations.json`: every entry has `status == "approved"`, non-empty `signed_by` and `signed_date`.
- **Canonical JSON Normalization:**
  - Recursively normalize `-0.0 -> 0.0`; fail immediately on any `NaN` or `±Inf`.
  - Sort all dict keys lexicographically; strip volatile metadata allowlist (`wall_s`, `wall_ms`, `created_at_ms`, `unix`, `host_path`, `godot_version`).
- **Tolerance Engine:**
  - `data`: exact SHA-256 & count match (`0` tolerance).
  - `combat.tier1`: exact string/int/bool match; float `abs(a - b) <= 1e-9` (exempted only when `fixture` matches an approved `DEV-*` with `oracle_mode == "fix_in_rust"` AND passes its `verification_rule`).
  - `combat.tier2`: exact causal delta `<= 1e-9` across 70 Dao Do + 379 pairs; `not_run` (`633`) exact `0.0` delta.
  - `combat.tier3`: Wilson 95% CI overlap within `±0.015` (`±1.5%`) on win rate AND two-sample Kolmogorov–Smirnov test `D <= 1.63 * sqrt((n1+n2)/(n1*n2))` (`alpha = 0.01`) on `t_ms` and end HP.
  - `actions`: exact `ok`/`code`/delta match, `|money_gap| <= 1e-5`, float `abs_tol = 1e-6`.
  - `soak`: all 35 boolean checks PASS + numeric metric within `[envelope_min, envelope_max]`.

### 2.6 Gate 0.5 Mutation Test — 18 Real Already-Fixed Bugs

Run in an isolated scratch checkout (`oracle-ref-v1` worktree, never dirtying main); re-inject 1 bug per run -> **every single mutant MUST turn `oracle_diff.py` RED** (or spawn a targeted Track B test if it slips through):

| # | Bug ID & Source Commit | Real File & Injected 1-Line Mutant | Expected Red Oracle |
|---:|---|---|---|
| 1 | `MUT-01` (`64b8fa496`) | `src/gameplay/session/session_succession.gd` (`_promote_heir_purse`): drop heir purse ledger booking (`-231.91 LT` leak) | `actions` (`succeed_heir` `money_gap > 1e-5`) |
| 2 | `MUT-02` (`64b8fa496`) | `src/gameplay/crafting/refinery.gd`: skip Great Project kiln fee pre-check on `tier_raise` | `actions` (`tier_raise` refusal/purse delta) |
| 3 | `MUT-03` (`64b8fa496`) | `src/gameplay/economy/market_auctions.gd` (`_settle_lot`): skip reserve floor re-check at settlement | `actions` (`auction_pass`/`settle` delta + escrow) |
| 4 | `MUT-04` (`64b8fa496`) | `src/gameplay/events/event_engine.gd`: remove dead-NPC guard on follow-up scheduling | `actions` / `soak` (dead-NPC follow-up invariant) |
| 5 | `MUT-05` (`64b8fa496`) | `src/gameplay/interaction/interaction_service.gd`: drop open+overdue loan write-off on debtor death | `soak` / `actions` (`money_gap` / loan ledger) |
| 6 | `MUT-06` (`64b8fa496`) | `src/gameplay/sects/sect_politics.gd`: drop conquest loyalist drift update (`MapChange.transfer` missing `gd`) | `soak` / `actions` (sect territory/loyalty delta) |
| 7 | `MUT-07` (`64b8fa496`) | `src/gameplay/combat/fight/build_preflight_analyzer.gd`: skip `art_tag_grant` / `root_lacks` check | `combat.tier1` (`compile_cases`) |
| 8 | `MUT-08` (`64b8fa496`) | `native/fight_core/src/build_compiler.hpp`: break `extra_elements >= 0.15` conversion threshold (set `> 0.50`) | `combat.tier2` (`edge_probes.extra_elements`) |
| 9 | `MUT-09` (`7ba54bce1`) | `src/gameplay/session/game_session.gd`: skip outsider affordability check on `tinh_that` GP breakthrough bonus | `actions` (`breakthrough` odds/fee delta) |
| 10 | `MUT-10` (`951ca6c51`) | `src/gameplay/dao_do/side_tree.gd`: skip ownership-loss refund when bound artifact is discarded | `actions` (`discard_bound_artifact` point delta) |
| 11 | `MUT-11` (`1fc51d585`) | `src/gameplay/world/npc_arc_engine.gd` / `world_sim_core.cpp`: allow sworn-sibling (`ket_nghia`) lethal duel kill | `soak` (`biography_relationship_integrity.swk > 0`) |
| 12 | `MUT-12` (`5e225e476`) | `src/gameplay/world/world_ticker.gd`: allow master-disciple (`su_do`) lethal duel without fallout | `soak` (`biography_relationship_integrity.mdk > 0`) |
| 13 | `MUT-13` (`3f9e7dac1`) | `src/gameplay/world/dao_lineages.gd`: allow cap-128 eviction of active lineage (`living_members > 0`) | `soak` (active lineage count / integrity) |
| 14 | `MUT-14` (`7923300e9`) | `src/gameplay/session/game_session.gd`: omit clearing `last_divine_checkpoint_meta` cache on rollback/load | `soak` (`god-rollback` `rb_hash` / `rep_hash`) |
| 15 | `MUT-15` (`0f41feec5`) | `src/gameplay/events/event_engine.gd`: skip NPC pool invalidation on `is_player` succession flip | `soak` (`lvr` reload bit-identity split) |
| 16 | `MUT-16` (`e069a6278`) | `src/gameplay/world/world_db.gd`: drop `sect_defect`/`sect_join` life-ledger logging | `soak` (`semantic_ledger_audit` violation) |
| 17 | `MUT-17` (`9f3762d69`) | `src/gameplay/world/world_ticker_s2.gd`: disable `kd_fated_bt_mult` ceiling (`222`) | `soak` (`kd_checkpoints` OOB `> 242`) |
| 18 | `MUT-18` (`t7_fixes_exact` / `fight_engine.hpp`) | `native/fight_core/src/fight_engine.hpp`: invert `strip` tie-break order or drop `settle_talismans` draw order | `combat.tier1` (`t7_fixes_exact` / `t36_talismans_exact`) |

---

## 3. Exact Wave 1 Crate API Contracts

All DTOs in `sim-core` and `sim-api` follow two hard rules: **(1) struct or unit enum variants ONLY** (zero tuple variants, preventing `ts-rs` v12 tagged-enum panics), and **(2) `#[serde(tag = "type", rename_all = "snake_case")]`** on tagged enums.

### 3.1 `sim-core` (`v2/crates/sim-core/src/`)

```rust
// --- id.rs ---
use core::marker::PhantomData;
use serde::{Deserialize, Serialize};
use ts_rs::TS;

macro_rules! define_id {
    ($name:ident, $inner:ty) => {
        #[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize, TS)]
        #[serde(transparent)]
        pub struct $name(pub $inner);
    };
}

define_id!(PersonId, u32);
define_id!(SectId, u16);
define_id!(ProvinceId, u16);
define_id!(PlaceId, u16);
define_id!(RegionId, u8);
define_id!(ClanId, u16);
define_id!(BeastId, u32);
define_id!(ItemId, u32);
define_id!(EventInstanceId, u32);
define_id!(ArcId, u32);
define_id!(TieId, u32);
define_id!(MarketId, u16);
define_id!(AuctionId, u32);
define_id!(QuestId, u32);
define_id!(LineageId, u16);

/// Compile-time interned data definition handle.
/// INTENTIONALLY does NOT implement Serialize/Deserialize: saves MUST persist canonical string IDs.
#[derive(Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct DefId<T>(u32, PhantomData<fn() -> T>);
impl<T> Clone for DefId<T> { fn clone(&self) -> Self { *self } }
impl<T> Copy for DefId<T> {}
impl<T> DefId<T> {
    pub const fn from_raw(raw: u32) -> Self { Self(raw, PhantomData) }
    pub const fn as_u32(self) -> u32 { self.0 }
}

// --- rng.rs (ADR-0002) ---
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
pub enum RngStreamId {
    Session,
    Combat,
    WorldTick,
    Economy,
    Ties,
    Agency,
    Arcs,
    Events,
    Quests,
    GodMode,
    CastLife,
    Prose,
}

/// Deterministic RNG matching ADR-0002 invariants (PCG32-XSH-RR with explicit (seed, state) save).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DeterministicRng {
    pub seed: u64,
    pub state: u64,
}
impl DeterministicRng {
    pub fn from_seed(seed: u64) -> Self { /* PCG32 init: state=0; inc=(seed<<1)|1; step; state+=seed; step */ }
    pub fn from_key(key: &str) -> Self { Self::from_seed(u64::from(stable_hash(key))) }
    pub fn next_u32(&mut self) -> u32 { /* ... */ }
    pub fn next_u64(&mut self) -> u64 { /* ... */ }
    pub fn rand_f64(&mut self) -> f64 { /* [0.0, 1.0) */ }
    pub fn range_i64(&mut self, lo: i64, hi_inclusive: i64) -> i64 { /* ... */ }
    /// ADR-0002 Decision 6: consumes 0 draws when p.is_nan() || p <= 0.0 || p >= 1.0.
    pub fn chance(&mut self, p: f64) -> bool { /* ... */ }
    pub fn weighted_index(&mut self, weights: &[f64]) -> Option<usize> { /* matches rng_utils.gd */ }
    pub fn shuffle<T>(&mut self, slice: &mut [T]) { /* Fisher-Yates backward matching rng_utils.gd */ }
}

/// 32-bit FNV-1a over UTF-8 bytes (bit-identical to RngUtils.stable_hash & TextNorm._fnv1a_32_utf8).
pub fn stable_hash(s: &str) -> u32 { stable_hash_bytes(2_166_136_261, s.as_bytes()) }
pub fn stable_hash_continue(h: u32, s: &str) -> u32 { stable_hash_bytes(h, s.as_bytes()) }
pub fn stable_hash_bytes(mut h: u32, bytes: &[u8]) -> u32 {
    for &b in bytes { h = (h ^ u32::from(b)).wrapping_mul(16_777_619); }
    h
}

/// Named stream bank owned by GameSession (perturbing stream A never shifts stream B).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RngBank {
    pub root_seed: u64,
    pub streams: indexmap::IndexMap<RngStreamId, DeterministicRng>,
}
impl RngBank {
    pub fn new(root_seed: u64) -> Self { /* derives each stream via stable_hash("stream:<root_seed>:<id>") */ }
    pub fn stream(&mut self, id: RngStreamId) -> &mut DeterministicRng { /* ... */ }
    pub fn derive_keyed(&self, domain: &str, key: &str) -> DeterministicRng { /* ... */ }
}

// --- breakdown.rs (exact parity with src/core/math/breakdown.gd) ---
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
pub enum BreakdownOp { Set, Add, Mul, Clamp }

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
pub enum ClampBoundKind { Floor, Ceil, Range }

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
pub struct BreakdownStep {
    pub label: String,
    pub op: BreakdownOp,
    pub value: f64,
    pub after: f64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pct: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub lo: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub hi: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub bound_kind: Option<ClampBoundKind>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub clamped_side: Option<ClampBoundKind>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
pub struct Breakdown {
    pub label: String,
    pub total: f64,
    pub steps: Vec<BreakdownStep>,
}
impl Breakdown {
    pub fn new(label: impl Into<String>) -> Self;
    pub fn base(mut self, step_label: impl Into<String>, value: f64) -> Self;
    pub fn add(mut self, step_label: impl Into<String>, value: f64) -> Self;
    pub fn mul(mut self, step_label: impl Into<String>, factor: f64) -> Self;
    /// Skipped when pct.abs() <= 1e-6; multiplies by (1.0 + pct / 100.0).
    pub fn add_pct(mut self, step_label: impl Into<String>, pct: f64) -> Self;
    /// Records Clamp step only when |clamped - before| > 1e-6.
    pub fn clamp_to(mut self, lo: f64, hi: f64, step_label: impl Into<String>, bound_kind: Option<ClampBoundKind>) -> Self;
    pub fn fmt_number(v: f64, pct: bool) -> String;
}

// --- text_norm.rs (exact parity with src/core/text_norm.gd) ---
pub struct TextNorm;
impl TextNorm {
    pub const DEFAULT_SLOT_MAX_BYTES: usize = 64;
    pub const MIN_SLOT_MAX_BYTES: usize = 16;
    pub const DEFAULT_SLOT_STEM: &'static str = "save";
    pub const RESERVED_SLOT_PREFIX: &'static str = "slot_";
    pub fn to_nfc(s: &str) -> String;
    pub fn fold(s: &str) -> String;
    pub fn is_windows_reserved(stem: &str) -> bool;
    pub fn safe_slot_stem(raw: &str, max_bytes: usize) -> String;
}

// --- error.rs ---
#[derive(Debug, thiserror::Error)]
pub enum SimError {
    #[error("missing entity {kind}:{id}")]
    MissingEntity { kind: &'static str, id: String },
    #[error("duplicate key '{key}' in {file} at {path}")]
    DuplicateKey { file: String, path: String, key: String },
    #[error("both monolith '{stem}.json' and shard dir '{stem}/_shard_manifest.json' exist")]
    DualShardAndMonolith { stem: String },
    #[error("invalid schema/version in {file}: {detail}")]
    SchemaVersionInvalid { file: String, detail: String },
    #[error("data load error in {file}: {detail}")]
    DataLoad { file: String, detail: String },
    #[error("save corrupt: {detail}")]
    SaveCorrupt { detail: String },
    #[error("save budget exceeded ({kind}: {actual} > {limit})")]
    SaveBudgetExceeded { kind: &'static str, actual: usize, limit: usize },
    #[error("save nesting depth exceeded (> {max_depth})")]
    SaveDepthExceeded { max_depth: usize },
    #[error("money ledger conservation violated: |gap|={gap_abs}")]
    LedgerConservationViolation { gap_abs: f64 },
    #[error("invalid command '{command}': {reason}")]
    InvalidCommand { command: String, reason: String },
    #[error("action refused '{action}': {reason}")]
    ActionRefused { action: String, reason: String },
}

// --- save_envelope.rs (bounded streaming zstd + depth/container-bounded rmp-serde) ---
pub const SAVE_MAGIC_V2: [u8; 4] = *b"TTV2";
pub const SAVE_MAGIC_TTDB: [u8; 4] = *b"TTDB";
pub const MAX_SAVE_UNCOMPRESSED_BYTES: usize = 256 * 1024 * 1024;
pub const MAX_SAVE_DEPTH: usize = 1024;
pub const MAX_SAVE_SEQ_LEN: usize = 2_000_000;
pub const MAX_SAVE_MAP_LEN: usize = 2_000_000;
pub const MAX_SAVE_STRING_BYTES: usize = 16 * 1024 * 1024;

#[derive(Debug, Clone, Copy)]
pub struct DecodeLimits {
    pub max_uncompressed_bytes: usize,
    pub max_depth: usize,
    pub max_seq_len: usize,
    pub max_map_len: usize,
    pub max_string_bytes: usize,
}
impl Default for DecodeLimits { /* constants above */ }

pub struct SaveEnvelope;
impl SaveEnvelope {
    /// Encodes with rmp-serde named maps (`to_vec_named`) + zstd (native) or gzip (wasm32).
    pub fn encode_named<T: Serialize>(value: &T) -> Result<Vec<u8>, SimError>;
    /// Streaming decompression with `Read::take(limits.max_uncompressed_bytes + 1)` +
    /// custom `BoundedDeserializer` enforcing depth <= 1024, seq/map/string caps before allocation.
    pub fn decode_named<T: serde::de::DeserializeOwned>(bytes: &[u8], limits: DecodeLimits) -> Result<T, SimError>;
}
```

### 3.2 `sim-data` (`v2/crates/sim-data/src/`)

```rust
use std::path::{Path, PathBuf};
use std::sync::Arc;
use indexmap::IndexMap;
use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use sim_core::{DefId, SimError};

/// Matches docs/data-sharding-plan.md _shard_manifest.json contract.
#[derive(Debug, Clone, Deserialize, JsonSchema)]
pub struct ShardManifestV1 {
    pub schema_version: u32,
    pub format: String, // must equal "shard_manifest_v1"
    pub stem: String,
    pub merge: IndexMap<String, ShardMergeRule>,
    pub shards: Vec<String>,
}

#[derive(Debug, Clone, Deserialize, JsonSchema)]
#[serde(untagged)]
pub enum ShardMergeRule {
    Simple(ShardMergeStrategy),
    Detailed { strategy: ShardMergeStrategy, unique_key: Option<String> },
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize, JsonSchema)]
#[serde(rename_all = "snake_case")]
pub enum ShardMergeStrategy { Scalar, Meta, ConcatList, MergeDict }

#[derive(Debug, Clone)]
pub struct DataSourceConfig {
    pub base_dir: PathBuf,
    pub override_dir: Option<PathBuf>,
}

/// Deterministic string -> DefId<T> interner (sorted canonical strings, never serialized as u32).
#[derive(Debug, Clone)]
pub struct StringInterner<T> {
    to_id: IndexMap<String, DefId<T>>,
    to_str: Vec<String>,
}
impl<T> StringInterner<T> {
    pub fn new() -> Self;
    pub fn intern(&mut self, key: &str) -> DefId<T>;
    pub fn get(&self, key: &str) -> Option<DefId<T>>;
    pub fn resolve(&self, id: DefId<T>) -> Option<&str>;
    pub fn len(&self) -> usize;
}

/// Lossless 88-active-JSON registry + typed interned indexes.
#[derive(Debug)]
pub struct GameData {
    /// Keyed by stem (e.g. "combat_effects", "world_history"), sorted deterministically.
    pub raw_files: IndexMap<String, serde_json::Value>,
    /// Per-file canonical SHA-256 + schema metadata for Wave 1 data_summary parity.
    pub fingerprints: IndexMap<String, DataFileFingerprint>,
    pub merkle_sha256: String,
    pub interners: DataInterners,
    /// Wave 1 typed configs (expanded across Waves 2-4):
    pub observer_mode: ObserverModeData,
    pub audio_config: AudioConfigData,
    pub world_generation: WorldGenerationData,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DataFileFingerprint {
    pub stem: String,
    pub sharded: bool,
    pub schema_version: u64,
    pub extra_versions: IndexMap<String, u64>,
    pub canonical_sha256: String,
    pub top_level_keys: Vec<String>,
}

/// Strict duplicate-key rejecting JSON parser + _shard_manifest.json merger.
pub struct DataLoader;
impl DataLoader {
    /// Native disk loader:
    /// 1. Scans `base_dir/*.json` AND `base_dir/<dir>/_shard_manifest.json` (ignores `l10n/`, `archive/`, and subdirs lacking `_shard_manifest.json`).
    /// 2. Rejects simultaneous `<stem>.json` + `<stem>/_shard_manifest.json` with `SimError::DualShardAndMonolith`.
    /// 3. Rejects duplicate object keys in any JSON or across `merge_dict` / `concat_list(unique_key)` shards.
    /// 4. Enforces `schema_version >= 1` + `provinces_version >= 1` (`provinces`) + `world_data_version >= 1` (`world_history`).
    /// 5. If `override_dir` is Some, overlays matching stems/keys cleanly with identical validation.
    pub fn load_from_dir(cfg: &DataSourceConfig) -> Result<Arc<GameData>, SimError>;

    /// WASM / test in-memory loader over pre-fetched `(rel_path -> utf8_bytes)` map (identical validation).
    pub fn load_from_memory(files: &IndexMap<String, Vec<u8>>) -> Result<Arc<GameData>, SimError>;

    /// Emits Draft 2020-12 JSON Schemas (schemars v1) for all 88 active top-level DTOs.
    pub fn export_all_schemas() -> IndexMap<String, schemars::Schema>;
}
```

### 3.3 `sim-state` (`v2/crates/sim-state/src/`)

```rust
use indexmap::IndexMap;
use serde::{Deserialize, Serialize};
use sim_core::{
    ArcId, AuctionId, BeastId, ClanId, EventInstanceId, ItemId, LineageId,
    MarketId, PersonId, PlaceId, ProvinceId, QuestId, RegionId, SectId, SimError, TieId,
};

/// Disjoint-field WorldDB: systems borrow `&mut db.people` and `&db.sects` simultaneously with zero RefCell.
#[derive(Debug, Default, Serialize, Deserialize)]
pub struct WorldDB {
    pub people: IndexMap<PersonId, PersonRecord>,
    pub sects: IndexMap<SectId, SectRecord>,
    pub places: IndexMap<PlaceId, PlaceRecord>,
    pub regions: IndexMap<RegionId, RegionRecord>,
    pub provinces: IndexMap<ProvinceId, ProvinceRecord>,
    pub clans: IndexMap<ClanId, ClanRecord>,
    pub beasts: IndexMap<BeastId, BeastRecord>,
    pub items: IndexMap<ItemId, ItemRecord>,
    pub ties: IndexMap<TieId, TieRecord>,
    pub markets: IndexMap<MarketId, MarketRecord>,
    pub auctions: IndexMap<AuctionId, AuctionRecord>,
    pub events: IndexMap<EventInstanceId, EventRecord>,
    pub quests: IndexMap<QuestId, QuestRecord>,
    pub arcs: IndexMap<ArcId, ArcRecord>,
    pub lineages: IndexMap<LineageId, LineageRecord>,
    pub money_pools: IndexMap<MarketId, MarketMoneyPools>,
    pub money_books: MoneyBooks,
    pub world_meta: WorldMeta,
    pub id_alloc: IdAllocator,
    #[serde(skip)]
    pub indices: WorldIndices, // lazily rebuilt on load; O(1) living/owner/tie/relic lookups
}

#[derive(Debug, Default, Clone, Serialize, Deserialize)]
pub struct MarketMoneyPools {
    pub commons_pool: f64,
    pub lost_stash: f64,
}

#[derive(Debug, Default, Clone, Serialize, Deserialize)]
pub struct MoneyBooks {
    pub minted: IndexMap<String, f64>,
    pub burned: IndexMap<String, f64>,
    pub player_net: f64,
    pub season_start_m: f64,
    pub season_opened: bool,
}

/// Atomic mutation plan emitted by pure crates (sim-character, sim-dao, sim-combat).
#[derive(Debug, Default, Clone)]
pub struct MutationBatch {
    pub ops: Vec<WorldMutation>,
}

#[derive(Debug, Clone)]
pub enum WorldMutation {
    TransferStones { from: MoneyHolder, to: MoneyHolder, amount: f64, cause: String },
    MintStones { to: MoneyHolder, amount: f64, cause: String },
    BurnStones { from: MoneyHolder, amount: f64, cause: String },
    SetPersonPurseDelta { person: PersonId, delta: f64 },
    GiveItem { owner: ItemOwner, item: ItemRecord },
    RemoveItem { item_id: ItemId },
    SetPersonRealm { person: PersonId, realm_index: u8, stage: u8 },
    AppendEvent { event: EventRecord },
}

impl MutationBatch {
    pub fn apply(self, db: &mut WorldDB, player_stones: &mut i64) -> Result<MutationReceipt, SimError>;
}

// --- ledger.rs (Formula H conservation: ΔM = minted - burned - player_net, |gap| < 1e-5) ---
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum MoneyHolder {
    Sect(SectId),
    Npc(PersonId),
    Pool(MarketId),
    Stash(MarketId),
    AuctionEscrow(AuctionId), // tracked off-M or explicitly reconciled per lot restore
    Player,
}

pub struct MoneyLedger<'a> {
    pub db: &'a mut WorldDB,
    pub player_stones: Option<&'a mut i64>,
}
impl<'a> MoneyLedger<'a> {
    pub const MAX_DIVINE_STONES_PER_OP: f64 = 1_000_000.0;
    pub const CONSERVATION_EPSILON: f64 = 1e-5;

    pub fn open_season(&mut self);
    pub fn balance(&self, holder: MoneyHolder) -> f64;
    pub fn total_world_money(&self) -> f64;
    /// Whole-stone floor when Player is a side; pre-validates destination before debiting source.
    pub fn transfer(&mut self, from: MoneyHolder, to: MoneyHolder, amount: f64, cause: &str) -> f64;
    pub fn transfer_above_floor(&mut self, from: MoneyHolder, to: MoneyHolder, amount: f64, floor_bal: f64, cause: &str) -> f64;
    pub fn mint(&mut self, to: MoneyHolder, amount: f64, cause: &str) -> f64;
    pub fn burn(&mut self, from: MoneyHolder, amount: f64, cause: &str) -> f64;
    pub fn pay_out(&mut self, from: MoneyHolder, pays: &[(MoneyHolder, f64)], cause: &str) -> f64;
    pub fn collect_in(&mut self, takes: &[(MoneyHolder, f64)], to: MoneyHolder, cause: &str) -> f64;
    /// Returns (ΔM) - (sum(minted) - sum(burned) - player_net). Must satisfy |gap| < 1e-5.
    pub fn conservation_gap(&self) -> f64;
    pub fn assert_conserved(&self) -> Result<(), SimError>;
}
```

### 3.4 `sim-api` (`v2/crates/sim-api/src/`)

```rust
use indexmap::IndexMap;
use serde::{Deserialize, Serialize};
use sim_core::Breakdown;
use ts_rs::TS;

// --- error_dto.rs ---
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct SimErrorDto {
    pub code: String,
    pub message: String,
}

// --- frontend_block.rs (EXACT 9 top-level keys + 19 observer_auto_pause sub-keys, ADR-0007) ---
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export)]
pub enum ObserverSpeed {
    #[serde(rename = "1x")] X1,
    #[serde(rename = "4x")] X4,
    #[serde(rename = "10x")] X10,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export)]
pub enum AutoPausePreset { Quiet, Story, Everything, Custom }

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export)]
pub enum TravelerFilter { Off, Watched, ArcLeads, Elites }

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export)]
pub enum MapLens {
    SectRealms, LiveDramas, TitansRelics, LegacyRuins, Terrain,
    Development, Goods, DiplomaticWar, MarketAuctions, QiDanger,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export)]
pub enum RiskBand { None, Low, Medium, High, CanKill }

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum OutlinerPin {
    Id { value: String },
    Entry { data: serde_json::Value },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct MapTravelerFilter {
    pub mortal: TravelerFilter,   // default: Off
    pub observer: TravelerFilter, // default: Watched
}

/// Exact 19 sub-keys matching game_session.gd:68-107 (17 trigger booleans + preset + spoiler_safe_duels).
/// Note: `watched_npc_major_bond` defaults to `false` (matching presets.story & FRONTEND_AUTO_PAUSE_DEFAULTS).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct ObserverAutoPauseConfig {
    pub watched_npc_death: bool,                   // true
    pub watched_npc_duel: bool,                    // true
    pub world_realm_ascension_hoa_than_plus: bool, // true
    pub watched_sect_war_or_treaty: bool,          // true
    pub watched_sect_succession_or_rebellion: bool,// true
    pub world_catastrophe_or_cycle: bool,          // true
    pub watched_betrayal: bool,                    // true
    pub watched_npc_arc_climax: bool,              // true
    pub watched_milestone: bool,                   // true
    pub watched_npc_realm_breakthrough: bool,      // true
    pub watched_npc_major_bond: bool,              // false (resolved drift vs catalog)
    pub watched_arc_stage_advance: bool,           // false
    pub world_artifact_forged_or_claimed: bool,    // false
    pub world_era_change: bool,                    // true
    pub run_until_target_reached: bool,            // true
    pub era_shift: bool,                           // true
    pub great_power_shift: bool,                   // true
    pub preset: AutoPausePreset,                   // Story
    pub spoiler_safe_duels: bool,                  // true
}

/// Exact 9 top-level ADR-0007 keys.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct FrontendBlock {
    pub outliner_pins: Vec<OutlinerPin>,                       // 1 (preserved on succession)
    pub focus_baselines: IndexMap<String, serde_json::Value>,  // 2 (cleared on succession)
    pub once_per_bottleneck: bool,                             // 3 (cleared on succession)
    pub once_per_lifespan: bool,                               // 4 (cleared on succession)
    pub observer_last_run_speed: ObserverSpeed,                // 5 (preserved)
    pub observer_auto_pause: ObserverAutoPauseConfig,          // 6 (preserved)
    pub observer_drawer_open: bool,                            // 7 (preserved)
    pub map_traveler_filter: MapTravelerFilter,                // 8 (preserved)
    pub observer_map_lens: MapLens,                            // 9 (preserved; decodes legacy "map_lens")
}

impl FrontendBlock {
    /// Per-field fallback decoder: malformed/missing fields fall back individually; never fails sim load.
    /// Applies `quiet` preset override (`great_power_shift/watched_betrayal/watched_milestone = false`)
    /// before reading explicit trigger booleans, matching game_session.gd:922-928.
    pub fn decode_lenient(raw: &serde_json::Value) -> Self;
    /// Clears ONLY the 3 life-scoped mortal keys (`focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`).
    pub fn clear_life_scoped(&mut self);
}

// --- audio_cue.rs (exact 5 buses, 9 music pools, 5 ambience pools from audio_config.json) ---
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export)]
pub enum AudioBus { Master, Music, Ambience, Sfx, Ui }

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export)]
pub enum MusicPool {
    Menu, EventSpecial, Tribulation, Calamity, War,
    SectTheme, MapPeace, MapPeaceSolo, MapPeaceMedieval,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export)]
pub enum AmbiencePool { MapDefault, AbodeSanctum, MarketAuction, TribulationStorm, WinterPeaks }

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "type", rename_all = "snake_case")]
#[ts(export)]
pub enum AudioCue {
    PlaySfx { cue_id: String, volume_db_offset: f32, pitch_jitter: bool },
    PlayUi { cue_id: String, cooldown_ms: u32 },
    SetMusicContext { pool: MusicPool, sect_id: Option<String>, interrupt: bool },
    SetAmbiencePool { pool: Option<AmbiencePool>, fade_sec: f32 },
    DuckAmbience { duck_db: f32, duration_sec: f32 },
    CombatStem { stem_id: String, layer: u8, intensity: f32 },
}

// --- commands.rs & queries.rs (strict struct/unit variants, zero tuple variants) ---
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "type", rename_all = "snake_case")]
#[ts(export)]
pub enum Command {
    Ping { seq: u32 },
    NewWorld {
        #[ts(type = "string")] // u64 serialized as string or safe i53 to avoid JS float precision loss
        seed: String,
        preset: String,
        mode: String,
        origin_id: Option<String>,
    },
    AdvanceSeason { count: u32 },
    UpdateFrontendBlock { patch: serde_json::Value },
    ClearFrontendLifeScope,
    /// Uniform bridge for all 164 map_window_router.gd actions (typed variants promote incrementally in Waves 2-4).
    DispatchAction { action: String, args: Vec<serde_json::Value> },
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct CommandResponse {
    pub ok: bool,
    pub state_rev: u32,
    pub clock_year: i32,
    pub clock_season: u8,
    pub payload: serde_json::Value,
    pub toasts: Vec<String>,
    pub audio_cues: Vec<AudioCue>,
    pub error: Option<SimErrorDto>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum QueryRequest {
    Clock,
    DataSummary,
    FrontendBlock,
    WorldOverview,
    StateHash,
    WindowView { window: String, subject: String },
    BreakdownPreview { subject: String },
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum QueryResponse {
    Clock { year: i32, season: u8, abs_season: i32, mode: String, sandbox: bool },
    DataSummary { active_files: u32, merkle_sha256: String, provinces: u32, dao_do_nodes: u32, combat_effects: u32 },
    FrontendBlock { block: FrontendBlock },
    WorldOverview { year: i32, season: u8, living_people: u32, active_sects: u32, money_total: f64, money_gap_abs: f64 },
    StateHash { sim_hash: String, frontend_hash: String },
    WindowView { window: String, data: serde_json::Value },
    BreakdownPreview { breakdown: Breakdown },
    Error { error: SimErrorDto },
}
```

### 3.5 `sim-bridge` (`v2/crates/sim-bridge/src/`)

```rust
// --- frame.rs (bytemuck hot binary layout + compile-time offset assertions + TS FRAME_LAYOUT) ---
use bytemuck::{Pod, Zeroable};
use serde::{Deserialize, Serialize};
use ts_rs::TS;

pub const FRAME_MAGIC: u32 = 0x5454_4446; // "TTDF"
pub const FRAME_FORMAT_VERSION: u16 = 1;

#[repr(C)]
#[derive(Debug, Clone, Copy, Pod, Zeroable)]
pub struct FrameHeader {
    pub magic: u32,          // offset 0
    pub version: u16,        // offset 4
    pub scene_kind: u16,     // offset 6  (0=Map, 1=DaoDo, 2=Fight)
    pub frame_seq: u32,      // offset 8
    pub state_rev: u32,      // offset 12
    pub entity_count: u32,   // offset 16
    pub vfx_count: u32,      // offset 20
    pub checksum_fnv1a: u32, // offset 24
    pub _reserved: u32,      // offset 28
}
const _: () = assert!(core::mem::size_of::<FrameHeader>() == 32);
const _: () = assert!(core::mem::offset_of!(FrameHeader, entity_count) == 16);
const _: () = assert!(core::mem::offset_of!(FrameHeader, checksum_fnv1a) == 24);

#[repr(C)]
#[derive(Debug, Clone, Copy, Pod, Zeroable)]
pub struct MapEntityInstance {
    pub x: f32,              // offset 0
    pub y: f32,              // offset 4
    pub scale: f32,          // offset 8
    pub flags: u32,          // offset 12 (bit0=watched, bit1=sect_leader, bit2=arc_lead, bit3=elite)
    pub entity_id: u32,      // offset 16
    pub color_rgba8: u32,    // offset 20
    pub icon_slot: u16,      // offset 24
    pub realm_tier: u8,      // offset 26
    pub _pad: u8,            // offset 27
    pub progress_01: f32,    // offset 28
}
const _: () = assert!(core::mem::size_of::<MapEntityInstance>() == 32);
const _: () = assert!(core::mem::offset_of!(MapEntityInstance, entity_id) == 16);

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[ts(export)]
pub struct FrameLayoutSpec {
    pub magic: u32,
    pub version: u16,
    pub header_bytes: u32,
    pub map_entity_bytes: u32,
    pub header_offsets: FrameHeaderOffsets,
    pub map_entity_offsets: MapEntityOffsets,
}
// Exported as `v2/packages/bridge-types/src/generated/frame_layout.ts` alongside `ts-rs` types.

// --- json_bridge.rs (single wire codec shared identically by desktop-napi and wasm-bindgen) ---
pub struct SimBridge {
    session: sim_session::GameSession,
    frame_seq: u32,
}
impl SimBridge {
    pub fn new(data: std::sync::Arc<sim_data::GameData>) -> Self;
    pub fn dispatch_json(&mut self, cmd_json: &str) -> String;
    pub fn query_json(&self, req_json: &str) -> String;
    /// Packs FrameHeader + current scene's MapEntityInstance slice into owned Vec<u8>.
    pub fn pack_frame_bytes(&mut self) -> Vec<u8>;
    pub fn state_hash(&self) -> String;
}

// --- wasm.rs (#[cfg(feature = "wasm")]) ---
#[cfg(feature = "wasm")]
#[wasm_bindgen::prelude::wasm_bindgen]
pub struct WasmSimHandle {
    inner: SimBridge,
}
#[cfg(feature = "wasm")]
#[wasm_bindgen::prelude::wasm_bindgen]
impl WasmSimHandle {
    /// Accepts JSON object `{ "<rel_path>": "<utf8_json_str>" }` from Web Worker fetch bundle.
    #[wasm_bindgen(constructor)]
    pub fn new(files_json: &str) -> Result<WasmSimHandle, wasm_bindgen::JsValue>;
    pub fn dispatch_json(&mut self, cmd_json: &str) -> String;
    pub fn query_json(&self, req_json: &str) -> String;
    pub fn pack_frame_bytes(&mut self) -> Vec<u8>;
    pub fn state_hash(&self) -> String;
}
```

### 3.6 `desktop-napi` + Electron IPC/MessagePort Contract (`v2/desktop-napi/src/` & `v2/apps/desktop/`)

1. **Main-Thread Steam Actor (`v2/desktop-napi/src/steam_actor.rs`):**
   - Pinned strictly to the Electron main JS thread (`!Send`, stored in `thread_local!`).
   - Exported N-API methods:
     - `steamInit(appId: number, isPackagedRelease: boolean): SteamInitResult` — if `isPackagedRelease` and `steam_appid.txt` exists beside exe -> returns `{ ok: false, fatal: true, reason: "steam_appid_txt_forbidden_in_release" }`; calls `steamworks::restart_app_if_necessary(AppId(appId))`; initializes `steamworks::Client::init_app(AppId(appId))`.
     - `steamRunCallbacks(): void` — driven by Electron main `setInterval(..., 16)` after `app.whenReady()`.
     - Every `steamworks` callback registration wraps its closure in `std::panic::catch_unwind(std::panic::AssertUnwindSafe(...))`, logging errors to a bounded ring buffer instead of unwinding across `extern "C"`.
     - `steamSetRichPresence(key: string, value: string): boolean`
     - `steamCloudWriteSave(relPath: string, bytes: Uint8Array): boolean` (strictly validates relative filename via `TextNorm::safe_slot_stem`, scoped under `userData/saves/`).
2. **Dedicated Sim `std::thread` Actor (`v2/desktop-napi/src/sim_actor.rs`):**
   - `SimHost::new(dataDir: string, overrideDir?: string)` spawns ONE dedicated `std::thread::Builder::new().name("ttd-sim-actor".into())` owning `SimBridge` exclusively (bounded `sync_channel(64)`).
   - Exported async N-API methods (returning `Promise<...>`, zero main-thread blocking):
     - `dispatchJson(cmdJson: string): Promise<string>`
     - `queryJson(reqJson: string): Promise<string>`
     - `packFrame(): Promise<Uint8Array>` — allocates a fresh JS-owned `napi::bindgen_prelude::Uint8Array::new(bytes)` (**NEVER `Buffer::from_external`** — avoids V8 External Memory Cage aborts!).
     - `shutdown(): Promise<void>` — sends `SimReq::Shutdown` and `.join()`s the thread cleanly on Electron `before-quit`.
3. **Electron Main <-> Renderer Transport (`v2/apps/desktop/src/main/bridge.ts` & `preload.ts`):**
   - `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`.
   - Control plane (`dispatch`, `query`): `ipcRenderer.invoke('sim:dispatch', cmdJson)` / `ipcRenderer.invoke('sim:query', reqJson)` (**`ipcRenderer.sendSync` banned by ESLint**).
   - Hot frame plane (`bytemuck` bytes): Electron main creates `const { port1, port2 } = new MessageChannelMain()`, passes `port1` to renderer via `win.webContents.postMessage('sim:frame-port', null, [port1])`. On each frame pull (`sim:request-frame`), main takes `const u8 = await simHost.packFrame()`, transfers its detached `ArrayBuffer` via `port2.postMessage(u8.buffer, [u8.buffer])` (**zero `SharedArrayBuffer` across Electron processes**).
   - **Unified Frontend `GameClient` Interface (`v2/packages/bridge-types/src/client.ts`):**
     ```ts
     export interface GameClient {
       dispatch(cmd: Command): Promise<CommandResponse>;
       query(req: QueryRequest): Promise<QueryResponse>;
       onFrame(cb: (frameBuf: ArrayBuffer) => void): () => void;
       requestFrame(): void;
       dispose(): Promise<void>;
     }
     ```
     Both `ElectronGameClient` (preload `MessagePort` + `ipcRenderer.invoke`) and `WasmWorkerGameClient` (Web Worker `postMessage` + transferable `ArrayBuffer`) implement `GameClient` identically, so `apps/web` has **zero environment forks** in UI/render/audio code.

---

## 4. Parallel Lane Dispatch Order (Immediate Execution Map)

1. **Wave 0a (Parallel after `v2/.gdignore` + `.gitattributes` + `oracle-ref-v1` tag):**
   - Lane A (`helium-xhigh`): Root `v2/Cargo.toml`, `clippy.toml`, `.cargo/config.toml`, 13 skeleton crates, `desktop-napi` crate, Spike S4 (`ts-rs` + WASM + bounded `rmp-serde`).
   - Lane B (`helium-xhigh`): `v2/pnpm-workspace.yaml`, `tsconfig.base.json`, `eslint.config.mjs`, `packages/bridge-types`, `apps/desktop`, `apps/web`, Spikes S1 + S2 + S3.
   - Lane C (`helium-xhigh`): `v2/tools/v2_check.py`, `v2/AGENTS.md`, `v2/code-map.json`.
2. **Wave 0b (Parallel once `oracle-ref-v1` is tagged):**
   - Lane D (`helium-xhigh`): `v2/crates/sim-oracle-tests/oracle_deviations.json` + `tools/qa/export_data_summary.py` + `v2/tools/oracle_diff.py`.
   - Lane E (`helium-xhigh`): `tools/qa/export_formula_combat_oracle.gd` + `tools/qa/export_oracle.gd` + `soak_envelope.json`.
   - Lane F (`helium-xhigh`, isolated scratch worktree): Gate 0.5 18-bug mutation suite run.
3. **Wave 1 (Parallel once Gate 0 Blind Opus audit PASSES):**
   - Lane G (`neon-high` / `helium-xhigh`): `sim-core` + `sim-data` + `sim-state` + `sim-api` + minimal `sim-session` + `sim-bridge`.
   - Lane H (`helium-xhigh`): `desktop-napi` + Electron `ElectronGameClient` (`MessageChannelMain` + `SimHost` + `SteamActor`).
   - Lane I (`helium-xhigh`): `apps/web` `WasmWorkerGameClient` + minimal live `sim-data` bootstrap screen + `sim-cli` (`validate-data`, `export-schemas`, `export-ts`).