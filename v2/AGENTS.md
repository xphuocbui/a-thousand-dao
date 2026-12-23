# `v2/` Implementer Rules — Ten Thousand Daos

Canonical blueprint: [`../production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md`](../production/plans/v2-arch/ARCHITECTURE-BLUEPRINT.md).
System/crate lookup: [`code-map.md`](code-map.md) (generated from [`code-map.json`](code-map.json)).

## 1. Workspace DAG (9 Lib Crates + 5 Thin Leaves)

No cycles. One `v2/Cargo.lock`. All 9 library crates enforce `[lints] workspace = true` (`#![forbid(unsafe_code)]`, `unwrap_used`/`expect_used`/`panic`/`iter_over_hash_type = "deny"`).

| Layer | Crate | Direct Deps | Constraint |
|---:|---|---|---|
| L0 | `sim-core` | — | Determinism primitives (`Pcg32`, `gmath`, `gsort`, `Table`, `OrdMap`, `Breakdown`, `TextNorm`) |
| L1 | `sim-data` | `sim-core` | 88 JSONs + shards + `DefId` + census structs; drop raw `Value` after typing |
| L1-edge | `sim-api` | `sim-core` | Typed `Command`, ~23 `ViewReq`, ~25 `Preview`, `ts-rs` v12; NO `sim-state`/`sim-world`/`Value` |
| L2 | `sim-rules` | `sim-data` | **PURE** — never depends on `sim-state` |
| L3 | `sim-combat` | `sim-rules` | **PURE** — never depends on `sim-state`; `rayon` only under optional `parallel` feature |
| L3 | `sim-state` | `sim-data` | `WorldDb` (6 eager indices + `audit()`), `MoneyLedger` sole balance owner |
| L4 | `sim-world` | `sim-state`, `sim-combat` | Provinces, economy, auctions, sects, ties, memories, build gen, pruning |
| L5 | `sim-story` | `sim-world` | Events, quests, interaction verbs, cast life, scripted, evergreen, agency (no `session.rng`) |
| L6 | `sim-session` | `sim-story`, `sim-api` | `GameSession`, `pass_season`, worldgen, query, god mode, meta, `TTD2` save, `SimHost` |
| Leaf | `edge/sim-wasm` | `sim-session` | `wasm-bindgen` ONLY here (`cdylib`); standalone `[lints]` |
| Leaf | `edge/napi-sim` | `sim-session` | Excluded from `default-members`; standalone `[lints]` + `SAFETY:` comments |
| Leaf | `edge/napi-steam` | *(none)* | **Zero `sim-*` deps**; `steamworks = "=0.13.1"`; excluded from `default-members` |
| Leaf | `edge/sim-cli` | `sim-session` | Headless runner, oracle driver, bindings/schema export, replaces Godot `debug_terminal` |
| Leaf | `tests/sim-oracle-tests` | `sim-session` | **WRITE-LOCKED** oracle, mutation, fuzz, and soak tests |

No crate below `sim-session` may depend on `sim-api`.

## 2. Toolchain & Pooled Build Environment

- Rust: `rust-toolchain.toml` (`1.100.1`, MSRV `1.95`), `edition = "2024"`, `resolver = "3"`, `linker = "rust-lld"` (MSVC + WASM).
- JS/TS: `pnpm`, **`typescript = "6.0.3"`** (`typescript-eslint` requires `< 6.1.0`), React `19.3.1`, Vite `8.4.5`, Electron `45.8.2`.
- Renderer: **`WebGLRenderer` + GLSL (`three@0.188.0`) ONLY** — no `WebGPURenderer`, no TSL, no fallback abstraction.
- Saves: **`lz4_flex` `TTD2` everywhere** — NO in-app binary `TTDB`/`TKV2` decoder (`ruzstd`/`flate2`) inside `v2` (LOCKED 2026-12-23; use one-shot JSON export from frozen Godot).
- **Pooled build env vars** (never hardcode in `v2/.cargo/config.toml`):
  - `CARGO_TARGET_DIR=v2/.targets/slot-{0..5}`
  - `CARGO_BUILD_JOBS=2`
  - Optional `RUSTC_WRAPPER=sccache` (with `CARGO_INCREMENTAL=0`; omit `sccache` for solo incremental runs).

## 3. File-Size Limits & Legacy Reading

- `.rs`, `.ts`, `.tsx`, `.css`: **`<= 800` soft (warn) / `<= 1,200` hard (fail)**, excluding `#[cfg(test)]` blocks in `.rs`.
- Exempt: `**/src/generated/**` and `**/fixtures/**`.
- Pure DTO/match/CSS table files may carry `// LOC-WAIVER: <reason>` (or `/* LOC-WAIVER: <reason> */` in CSS) in the top 20 lines for up to **`1,500` lines** hard cap.
- **Legacy Godot reads `> 1,500` LOC:** Always locate symbols/ranges via `python -I tools/qa/gd_index.py` before reading targeted line slices — never read monolith `.gd` files whole.

## 4. Banned Patterns

| Banned | Required Alternative |
|---|---|
| `slotmap` | Dense monotonic `Table<Id, T>` |
| `std::collections::HashMap` / `HashSet` in `crates/` | `OrdMap` (`IndexMap` + `shift_remove`) or lookup-only `FxHashMap` |
| Derived `Ord` / `PartialOrd` on ID newtypes | Explicit `cmp_numeric` / `cmp_lex` |
| `.unwrap_or_default()` on required entity lookups | Return `Result<_, SimError>` / explicit domain branch |
| `ipcRenderer.sendSync`, `remote`, `nodeIntegration: true` | Async `MessageChannelMain` (`utilityProcess`) + sandbox |
| `Buffer::from_external` | Copy UTF-8 JSON bytes across bridge |
| `new THREE.*` outside `render/core` / `ResourceScope` | Register via `scope.own(x)` for deterministic reverse disposal |
| `as any`, `@ts-ignore` | Proper types / `ts-rs` generated DTOs |
| `#[ignore]`, unapproved `#[allow(clippy::...)]` in `crates/` | Fix the test or lint; no silent suppressions |
| `zstd*`, `openssl*`, `getrandom`, `rand`, `tsify*`, `tokio`, `chrono` | `lz4_flex`, `Pcg32`, `ts-rs` v12, sync JS-loop `SimHost` |
| Platform float math (`powf`, `exp`, `ln`, `sin`, `cos`, etc.) | `sim_core::gmath` (`libm`) |
| `serde_json::Value` in `sim-api` or bare `u64`/`i64` on wire | Typed DTO structs/tagged enums + `U64Str` |

## 5. Write-Lock Policy & Verification

Write-locked paths (fail `--check-locks` unless `ALLOW_LOCK_EDIT=1` is explicitly authorized):
- `v2/tests/sim-oracle-tests/**`
- `v2/tools/oracle_diff.py`
- `v2/clippy.toml`
- `v2/eslint.config.mjs`

Commands (run from repo root):
- Fast inner loop (`< 15 s`): `python -I v2/tools/v2_check.py [--crate <name>] [--check-locks]`
- Selective / JSON: `python -I v2/tools/v2_check.py --only sizes,banned,code-map --json`
- Full CI gate: `python -I v2/tools/v2_check.py --ci [--json]`
- Regenerate code map: `python -I v2/tools/v2_check.py --sync-code-map`

Keep `v2/` files LF-encoded (`v2/** text eol=lf`). Never run destructive git/shell commands or bare `grep`/`egrep`/`fgrep`.
