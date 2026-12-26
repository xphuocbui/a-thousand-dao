# RC_01: Consolidated Root-Cause Plan — Foundation Crates
RAW_INPUT: P0=8 P1=19 P2=31 P3=29
ROOT_CAUSES: P0=8 P1=13 P2=19 P3=10 FALSE_POSITIVES=5 DUPLICATES_MERGED=32

## Scope, Audit Accounting & Execution Guardrails

- **Crates & packages owned:** `v2/crates/sim-core`, `v2/crates/sim-api`, `v2/crates/sim-data`, `v2/crates/sim-state`, `v2/crates/sim-session/src/save_sparse*.rs` (plus tightly coupled `save_world.rs`/`save.rs` decoders and cross-crate caller updates required by foundation-crate contracts), and `v2/packages/bridge-types`.
- **Audits interrogated:** `R4_N01` (`P0=3 P1=2 P2=2 P3=4`), `R4_H01` (`P0=0 P1=2 P2=4 P3=6`), `R4_N02` (`P0=0 P1=7 P2=8 P3=3`), `R4_H02` (`P0=1 P1=3 P2=7 P3=4`), `R4_N06` (`P0=3 P1=3 P2=5 P3=4`), `R4_H06` (`P0=0 P1=1 P2=3 P3=8`), `R4_C03` (`0` foundation-crate items; all 52 items target `sim-world`/`sim-story`/`sim-session` gameplay), and `R4_C04` foundation slice (`P0-3`, `P1-2`, `P2-2`, `P2-6 [sim-api slice]`).
- **Conservation check:** `8 + 19 + 31 + 29 = 87` raw findings = `8 + 13 + 19 + 10` (`50` root causes) + `5` false positives + `32` merged duplicates.
- **Write-lock constraints (`v2/tools/v2_check.py:63-73`):**
  - `LOCKED_PATTERNS` forbids modifying `v2/Cargo.toml`, `v2/crates/*/Cargo.toml`, `v2/edge/*/Cargo.toml`, `v2/tests/sim-oracle-tests/**`, `v2/tools/oracle*.py`, `v2/tools/run_mutation_gate.py`, `v2/parity/**`, `v2/clippy.toml`, `v2/eslint.config.mjs` without `ALLOW_LOCK_EDIT=1`.
  - **NEVER** edit any `Cargo.toml` for tests (`RC01-P0-05` reverts `v2/crates/sim-api/Cargo.toml`).
  - `v2/tests/sim-oracle-tests/tests/spike_s4.rs:49` (`..FrontendBlock::default()`) is a legitimate companion edit forced by Wave 10's 4 new `FrontendBlock` fields; do not revert it — flag for explicit `ALLOW_LOCK_EDIT=1` approval at commit/CI time.
- **LOC ceilings (`v2/tools/v2_check.py:38-39, 534-545`):**
  - Rust soft cap is **800 LOC** (hard cap **1,200 LOC**, excluding `#[cfg(test)]`; note integration tests under `tests/` are counted in full). Web `v2/apps/web/src/` soft cap is **600 LOC**.
  - **Headroom watch before editing:** `v2/crates/sim-state/src/hydrate_godot.rs` is at `775` LOC (split before implementing `RC01-P2-15`/`RC01-P2-18`); `v2/crates/sim-data/src/records_entities.rs` is at `745` LOC (split or keep `<= 780` when implementing `RC01-P2-18`); `v2/crates/sim-data/tests/full_85_stems_parity.rs` is at `763` LOC.
- **Wire & binding regeneration order:** After applying `RC01-P1-01` (`FrontendBlock` reordering + `Option` fields) and `RC01-P1-10` (`TieRowDto::debt_strength`), run `ts-rs` export from `v2/` (where `v2/.cargo/config.toml` pins `TS_RS_EXPORT_DIR = "packages/bridge-types/src/generated"`), then rebuild `@ttd/bridge-types` (`pnpm --dir v2 --filter @ttd/bridge-types build`) to satisfy `RC01-P0-03` and `ts-rs-drift`.
- **Cross-lane handoff note (outside RC_01 scope):** `R4_H01 P2-3` also flagged `v2/crates/sim-session/tests/action_vectors_oracle.rs` (`1,005` LOC, owned by `sim-session`), and `R4_H02 P1-1` noted `v2/edge/sim-cli/src/rate_cast_cmd.rs:21-22` re-reading raw JSON; keep tracked in the `sim-session`/`edge` lane.

---

## P0 Root Causes

### RC01-P0-01: `sim_core::OrdMap` missing `FromIterator<(K, V)>` breaks `cargo check` (`E0277`) in `sim-session`
- **Merged Findings:** `[R4_N01 P0-1]`
- **Root Cause:** `v2/crates/sim-core/src/ord_map.rs:9-117` wraps `IndexMap<K, V>` with `Default` and inherent methods only, omitting `FromIterator<(K, V)>`. Downstream `sim-session` cannot implement it due to Rust's orphan rule, so Wave 10 `.collect()` calls into `OrdMap` fail compilation with `error[E0277]`.
- **v1 Reference:** N/A (v2 deterministic ordered-map wrapper).
- **Target Files:**
  - `v2/crates/sim-core/src/ord_map.rs:1-117`
  - Callers verified broken without this fix: `v2/crates/sim-session/src/host_views.rs:41`, `v2/crates/sim-session/src/host_views.rs:371-375`
- **Exact Fix Spec:**
  1. In `v2/crates/sim-core/src/ord_map.rs`, implement `FromIterator<(K, V)>` for `OrdMap<K, V>` (where `K: Eq + Hash`):
     ```rust
     impl<K: Eq + Hash, V> FromIterator<(K, V)> for OrdMap<K, V> {
         fn from_iter<T: IntoIterator<Item = (K, V)>>(iter: T) -> Self {
             Self(IndexMap::from_iter(iter))
         }
     }
     ```
  2. Add a `#[cfg(test)]` unit test in `v2/crates/sim-core/src/ord_map.rs` verifying `.collect::<OrdMap<_, _>>()` preserves deterministic insertion order and keeps original key slot position on duplicate-key overwrite.

### RC01-P0-02: `worldgen_cast_builds.rs` reads non-existent `gd.items_artifacts.sections` (`E0609` compile failure)
- **Merged Findings:** `[R4_H02 P0-1]`
- **Root Cause:** `ItemsArtifactsDef` in `v2/crates/sim-data/src/defs_items.rs:63-80` exposes `pub equip: OrdMap<String, DataVal>` directly (with no `sections` map), while `canonical_base_slot` in `v2/crates/sim-session/src/worldgen_cast_builds.rs:364` reads `gd.items_artifacts.sections.get("equip")`. Verified via cross-workspace scan as the sole broken `GameData` field path.
- **v1 Reference:** `assets/data/items_artifacts.json` top-level `"equip": {"base_slots": ..., "slot_roles": ...}`.
- **Target Files:**
  - `v2/crates/sim-session/src/worldgen_cast_builds.rs:359-384`
  - Reference definition: `v2/crates/sim-data/src/defs_items.rs:63-80`
- **Exact Fix Spec:**
  1. In `v2/crates/sim-session/src/worldgen_cast_builds.rs:364-377`, replace `let equip = gd.items_artifacts.sections.get("equip");` with `let equip = &gd.items_artifacts.equip;`.
  2. Update lines 371-377 to query `equip.get("base_slots").and_then(|m| m.get(slot_name)?.as_i64())` and `equip.get("slot_roles").and_then(|m| m.get(slot_name)?.as_list())` (`OrdMap::get` accepts `&str` via `Borrow<str>`).

### RC01-P0-03: `@ttd/bridge-types/dist/` declarations are stale vs `src/generated/` and `src/client.ts`
- **Merged Findings:** `[R4_C04 P0-3, R4_H01 P1-1]`
- **Root Cause:** Wave 10 regenerated `v2/packages/bridge-types/src/generated/*.ts` and edited `v2/packages/bridge-types/src/client.ts:14` and `src/index.ts:52,77` without rebuilding `v2/packages/bridge-types/dist/`, which `package.json:7-10` exports as `./dist/index.d.ts`. Currently `dist/generated/` is missing `FocusBaselineDto.d.ts` and `OutlinerPinDto.d.ts`, `dist/client.d.ts:12` omits `"en_PSEUDO"`, and 6 DTO `.d.ts` files (`Command`, `FrontendBlock`, `MapPlacePin`, `TravelerScope`, `ViewReq`, `WorldSummaryView`) plus `BreakdownStep.d.ts` are stale — masking `TS2345` errors in IDE/single-package checks and breaking external consumers.
- **v1 Reference:** N/A (v2 TypeScript workspace boundary contract).
- **Target Files:**
  - `v2/packages/bridge-types/dist/**` (rebuilt artifact)
  - `v2/packages/bridge-types/package.json:7-10` (reference)
  - `v2/tools/v2_check.py` (optional freshness check; not write-locked)
- **Exact Fix Spec:**
  1. After all `sim-api` DTO edits in this plan (`RC01-P1-01`, `RC01-P1-10`, `RC01-P3-01`), regenerate bindings from `v2/` via `cargo test -p sim-api -p sim-core --lib export_bindings` and run `pnpm --dir v2 --filter @ttd/bridge-types build`.
  2. Verify `dist/generated/` contains 100% of `src/generated/` stems (including `FocusBaselineDto.d.ts` and `OutlinerPinDto.d.ts`), `dist/client.d.ts` exports `"en_PSEUDO"`, and `pnpm --dir v2 typecheck` passes cleanly.
  3. (Optional gate hardening in `v2/tools/v2_check.py`: in `gate_ts_rs_drift` or a new check, verify every `src/generated/*.ts` stem has a corresponding up-to-date `dist/generated/*.d.ts`.)

### RC01-P0-04: `TRAVELER_ORDER` omits `"arc_leads"` and `"elites"`, breaking `pnpm typecheck` (`TS2345`) and bottom-bar cycling
- **Merged Findings:** `[R4_N01 P0-2, R4_H01 P2-1]`
- **Root Cause:** Wave 10 expanded `TravelerScope` in `v2/crates/sim-api/src/frontend_block.rs:12-23` to `"off" | "watched" | "arc_leads" | "elites" | "all"`, while `v2/apps/web/src/ui/shell/shell_host_helpers.ts:116` still defines `export const TRAVELER_ORDER = ["off", "watched", "all"] as const;`. Passing `session.travelerScope: TravelerScope` into `TRAVELER_ORDER.indexOf(session.travelerScope)` at `v2/apps/web/src/App.tsx:301` fails TypeScript `strict: true` compilation (`TS2345`) as soon as `@ttd/bridge-types` is built, and at runtime snaps `"arc_leads"`/`"elites"` back to `"off"` (`indexOf == -1`).
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\session\game_session.gd:54` (`["off", "watched", "arc_leads", "elites"]`) + v2 extension `"all"`.
- **Target Files:**
  - `v2/apps/web/src/ui/shell/shell_host_helpers.ts:1-20, 116`
  - Caller verified: `v2/apps/web/src/App.tsx:299-309`
- **Exact Fix Spec:**
  1. In `v2/apps/web/src/ui/shell/shell_host_helpers.ts`, import `type { TravelerScope } from "@ttd/bridge-types"` and replace line 116 with:
     ```ts
     export const TRAVELER_ORDER: readonly TravelerScope[] = [
       "off",
       "watched",
       "arc_leads",
       "elites",
       "all",
     ];
     ```
  2. Add a compile-time exhaustiveness check (e.g., `const _TRAVELER_SCOPE_CHECK: Record<TravelerScope, true> = { off: true, watched: true, arc_leads: true, elites: true, all: true }; void _TRAVELER_SCOPE_CHECK;`) so future `TravelerScope` additions cannot drift silently.

### RC01-P0-05: Unauthorized edit to write-locked `v2/crates/sim-api/Cargo.toml` fails `--only locks` and desyncs `v2/Cargo.lock`
- **Merged Findings:** `[R4_N01 P0-3]`
- **Root Cause:** Wave 10 added `[dev-dependencies]\nserde_json.workspace = true` to `v2/crates/sim-api/Cargo.toml:13-14` solely for one unit test (`world_summary_defaults_music_flags_when_absent` at `v2/crates/sim-api/src/view.rs:674-706`), violating `LOCKED_PATTERNS` (`v2/crates/*/Cargo.toml` in `v2/tools/v2_check.py:65`) and leaving `v2/Cargo.lock` stale (`sim-api` still lists only `["serde", "sim-core", "ts-rs"]`, breaking `cargo --locked`). All other `sim-api` unit tests deliberately use `serde::de::value::MapDeserializer` with zero dev-dependencies.
- **v1 Reference:** N/A (v2 CI write-lock & `--locked` build policy).
- **Target Files:**
  - `v2/crates/sim-api/Cargo.toml:13-15` (revert to `HEAD`)
  - `v2/crates/sim-api/src/view.rs:674-706`
  - Optional test destination: `v2/crates/sim-session/src/host_views.rs` (or `v2/crates/sim-session/tests/`)
  - Companion locked file note: `v2/tests/sim-oracle-tests/tests/spike_s4.rs:49`
- **Exact Fix Spec:**
  1. Remove `[dev-dependencies]\nserde_json.workspace = true` from `v2/crates/sim-api/Cargo.toml` so `git diff -- v2/crates/sim-api/Cargo.toml` is empty and `v2/Cargo.lock` matches `HEAD`.
  2. Replace `world_summary_defaults_music_flags_when_absent` in `v2/crates/sim-api/src/view.rs:674-706` with either:
     - a zero-dependency `serde::de::value::MapDeserializer` test (e.g., deserializing an empty map `MapDeserializer::<_, Error>::new(std::iter::empty::<(&str, &str)>())` into `WorldSummaryView` since `WorldSummaryView` derives `#[serde(default)]`, asserting `!old.player_at_war && !old.in_calamity`, plus constructing a `WorldSummaryView` with `player_at_war: true, in_calamity: true`), **AND**
     - move the full JSON round-trip removal test (`obj.remove("player_at_war"); obj.remove("in_calamity")`) into `v2/crates/sim-session/tests/` where `serde_json` is already a dependency.
  3. Keep `v2/tests/sim-oracle-tests/tests/spike_s4.rs:49` (`..FrontendBlock::default()`) — it is required for `spike_s4.rs` to compile with Wave 10's 13-field `FrontendBlock` — and document that `ALLOW_LOCK_EDIT=1` is explicitly required for `spike_s4.rs` only during `--ci` / commit.

### RC01-P0-06: 32 GiB OOM crash bypassing `MAX_TABLE_ID` in `import_people`/`import_sects`, `MoneyLedger` dense vectors, and `escrow.rs` (OOM-crashes `import_and_ledger.rs:451`)
- **Merged Findings:** `[R4_N06 P0-1, R4_H06 P1-1]`
- **Root Cause:** `Table::try_insert_with_id` enforces `id.get() <= MAX_TABLE_ID` (`1 << 24`), but:
  1. `import_people` (`import_tables.rs:88-117`) and `import_sects` (`import_tables.rs:125-145`) call `db.ledger.seed_balance(&Holder::Npc(id), ...)` / `seed_balance(&Holder::Sect(id), ...)` **before** `insert_row` validates `id.get() <= MAX_TABLE_ID`.
  2. `MoneyLedger::set_balance` (`ledger/mod.rs:175-180`), `set_npc_slot` (`ledger/mod.rs:196-201`), `pay_out_npcs` (`ledger/batch.rs:56-60`), and `settle_npc_baskets_and_stones_batch` (`ledger/batch.rs:203-207`) resize `npc_balances`/`sect_balances` unconditionally to `id.get() as usize + 1` with zero `MAX_TABLE_ID` bound (even when writing `0.0`).
  3. Existing unit test `v2/crates/sim-state/tests/import_and_ledger.rs:451` passes `"people": {"p4294967295": {}}`, triggering `npc_balances.resize(4_294_967_296, 0.0)` = **32 GiB** -> immediate process OOM abort!
  4. `escrow.rs:146-163` (`parse_holder_token`) accepts `"p4294967295"` / `"s4294967295"`, passing `decode_world_ttd2` and `check_escrow_invariant()` on a ~100-byte crafted `TTD2` save and triggering 32 GiB OOM on `release_fee`/`hold_fee`; `import_json.rs:163-174` and `check_finite` (`ledger/mod.rs:464-530`) never bound `player_id <= MAX_TABLE_ID` or `npc_balances.len()` / `sect_balances.len() <= MAX_TABLE_ID + 1`.
- **v1 Reference:** N/A (v2 dense `Vec<f64>` table/ledger memory safety contract; v1 used hash `Dictionary`).
- **Target Files:**
  - `v2/crates/sim-state/src/import_tables.rs:88-146`
  - `v2/crates/sim-state/src/import_json.rs:163-175`
  - `v2/crates/sim-state/src/ledger/mod.rs:170-206, 444-530`
  - `v2/crates/sim-state/src/ledger/batch.rs:54-65, 200-210`
  - `v2/crates/sim-state/src/ledger/escrow.rs:12-47, 146-166`
  - Tests: `v2/crates/sim-state/tests/import_and_ledger.rs:451`, `v2/crates/sim-session/tests/adversarial_fuzz.rs`
- **Exact Fix Spec:**
  1. In `import_tables.rs`: immediately after `let id: PersonId = key.parse()?;` (`:88`) and `let id: SectId = key.parse()?;` (`:125`), guard `if id.get() > MAX_TABLE_ID { return Err(SimError::SaveCorrupt { reason: format!("record id {key} exceeds {MAX_TABLE_ID}") }); }` **before** calling `seed_balance`.
  2. In `import_json.rs:167-174`: reject `player_id_parsed` when `pid.get() > MAX_TABLE_ID` with `SimError::SaveCorrupt`.
  3. In `ledger/mod.rs`:
     - In `set_npc_slot` (`:196`) and `set_balance` for `Holder::Sect` (`:175`): if `id.get() > MAX_TABLE_ID`, do not resize (return early; callers that return `SimResult` must reject `id.get() > MAX_TABLE_ID` up front — add `fn check_holder_id(holder: &Holder) -> SimResult<()>` called at top of `transfer`, `mint`, `burn`, `hold_fee`, `pay_out_npcs`). Also if `amount == 0.0 && idx >= vec.len()`, return without resizing!
     - In `check_finite` (`:464-530`): reject `self.npc_balances.len() > (MAX_TABLE_ID as usize) + 1`, `self.sect_balances.len() > (MAX_TABLE_ID as usize) + 1`, and `matches!(self.player_id, Some(pid) if pid.get() > MAX_TABLE_ID)`.
  4. In `ledger/batch.rs:56-60, 203-207`: reject `pid.get() > MAX_TABLE_ID` in `pay_out_npcs` (return `Err(SimError::Invariant { ... })`) and skip/guard `idx > MAX_TABLE_ID as usize` in `settle_npc_baskets_and_stones_batch`.
  5. In `ledger/escrow.rs:146-166`: in `parse_holder_token`, after parsing `PersonId` / `SectId`, reject `id.get() > MAX_TABLE_ID` with `SimError::Invariant`.
  6. Verify `import_and_ledger.rs:451` passes without OOM, and add adversarial regression tests in `sim-state` and `sim-session/tests/adversarial_fuzz.rs` for crafted `escrow_held` payer `"p4000000000"` / `"s4000000000"` and oversized `npc_balances` / `sect_balances`.

### RC01-P0-07: Guaranteed failing unit test `escrow_invariant_rejects_negative_hold` due to check ordering in `check_escrow_invariant`
- **Merged Findings:** `[R4_N06 P0-2]`
- **Root Cause:** In `v2/crates/sim-state/src/ledger/escrow.rs:88-104`, `check_escrow_invariant` checks `if self.escrow_deposited < 0.0 || self.escrow_released < 0.0` (lines 90-97) **before** iterating `self.escrow_held` (lines 98-104). Test `escrow_invariant_rejects_negative_hold` (lines 174-187) sets both `escrow_deposited = -5.0` and `whole_stones = -5`, expecting `"negative escrow hold"`, so it always fails with `"negative escrow cumulative total: deposited=-5, released=0"`.
- **v1 Reference:** N/A (v2 ledger invariant diagnostics).
- **Target Files:**
  - `v2/crates/sim-state/src/ledger/escrow.rs:88-105, 174-187`
- **Exact Fix Spec:**
  1. In `v2/crates/sim-state/src/ledger/escrow.rs`, move the `for (lot, hold) in self.escrow_held.iter()` validation loop (lines 98-104) **above** the `if self.escrow_deposited < 0.0 || self.escrow_released < 0.0` check (lines 90-97) so specific corrupt lot records are reported first.
  2. Add a companion unit test `escrow_invariant_rejects_negative_cumulative_totals` (with empty `escrow_held` and `escrow_deposited = -1.0` / `escrow_released = -1.0`) asserting the error contains `"negative escrow cumulative total"`.

### RC01-P0-08: Dictionary amplification OOM bomb in Tag-3 `TTD2` sparse reader (`save_sparse_io_reader.rs`)
- **Merged Findings:** `[R4_N06 P0-3]`
- **Root Cause:** `Writer` (`save_sparse_io.rs:26, 75, 92`) enforces `1 <= bytes.len() <= DICT_MAX_KEY_BYTES` (`32`), but `Reader::key` (`save_sparse_io_reader.rs:152-158`, `kind == 2`) and `Reader::val` (`:217-223`, `V_STR_ADD`) push empty or multi-megabyte strings into `self.dict`, and `Reader::dict_get` (`:44-48`) deep-clones the `String` on every reference. A `< 100 KiB` LZ4-compressed `TTD2` save storing an 8 MiB `dict[0]` followed by 4,000,000 2-byte `V_STR_REF(0)` entries expands to **32 TiB** of heap allocations while passing SHA-256, `MAX_TTD2_RAW_BYTES`, `MAX_MSGPACK_DEPTH`, and `MAX_PREALLOC_CAP`.
- **v1 Reference:** N/A (v2 `TTD2` tag-3 sparse security invariant).
- **Target Files:**
  - `v2/crates/sim-session/src/save_sparse_io.rs:26`
  - `v2/crates/sim-session/src/save_sparse_io_reader.rs:13-16, 150-162, 215-225`
  - Tests: `v2/crates/sim-session/tests/adversarial_fuzz.rs`
- **Exact Fix Spec:**
  1. Change `const DICT_MAX_KEY_BYTES: usize = 32;` in `v2/crates/sim-session/src/save_sparse_io.rs:26` to `pub(super) const DICT_MAX_KEY_BYTES: usize = 32;` and import it in `save_sparse_io_reader.rs`.
  2. In `Reader::key` (`kind == 2`, lines 152-158), reject `s.is_empty() || s.len() > DICT_MAX_KEY_BYTES` before `self.dict.push` with `Err(corrupt("dictionary key length out of bounds"))`.
  3. In `Reader::val` (`V_STR_ADD`, lines 217-223), reject `s.is_empty() || s.len() > DICT_MAX_KEY_BYTES` before `self.dict.push` with `Err(corrupt("dictionary value length out of bounds"))`.
  4. Add a regression test in `v2/crates/sim-session/tests/adversarial_fuzz.rs` crafting a `V_STR_ADD` with a 33-byte (and 0-byte) string and asserting `SimError::SaveCorrupt`.

---

## P1 Root Causes

### RC01-P1-01: Wave 10 `FrontendBlock` field insertion breaks positional MessagePack (`TTD2`) backwards compatibility AND omits legacy `first_steps_*` preservation
- **Merged Findings:** `[R4_N01 P1-1, R4_H01 P1-2]`
- **Root Cause:** Wave 10 added 4 fields (`outliner_pins_structured`, `focus_baselines_structured`, `first_steps_dismissed`, `first_steps_done`) to `FrontendBlock` (`v2/crates/sim-api/src/frontend_block.rs:154-179`) with two combined schema defects:
  1. **Positional wire break:** They were inserted at struct indices `[2..5]` instead of appended after `observer_map_lens` (`[9..12]`). `TTD2` tag-3 (`save_sparse.rs:218, 249, 424`) and tag-2 (`save_world.rs:45, 145`) serialize `FrontendBlock` **positionally** via `rmp_serde::encode::write` (arrays, not maps). Decoding any pre-Wave-10 9-element `TTD2` save reads `[2]` (`bool` `once_per_bottleneck`) into `Vec<OutlinerPinDto>` -> `SimError::SaveCorrupt`. (Verified `rmp-serde` serializes `TravelerScope` unit variants as strings via `serialize_str`, so `TravelerScope` variant insertion is wire-safe; ONLY `FrontendBlock` struct field order breaks!)
  2. **Legacy omission wipe:** `first_steps_dismissed: bool` and `first_steps_done: Vec<String>` cannot distinguish "omitted by legacy client" from "explicitly reset", so `merge_frontend_block` (`v2/crates/sim-session/src/host_frontend.rs:236-276`) never preserves `existing.first_steps_dismissed` or `existing.first_steps_done`, contradicting its own doc contract (`S01-P1-2`, `S12-P1-9`). Verified 0 callers in `v2/apps/web/` touch `first_steps_*` yet.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\ui\greybox\map_save_coordinator.gd` (`parse_frontend_block`).
- **Target Files:**
  - `v2/crates/sim-api/src/frontend_block.rs:154-277`
  - `v2/crates/sim-session/src/host_frontend.rs:59-88, 165-171, 228-276`
  - Generated bindings: `v2/packages/bridge-types/src/generated/FrontendBlock.ts` + `dist/`
- **Exact Fix Spec:**
  1. In `v2/crates/sim-api/src/frontend_block.rs:154-179`, move the 4 Wave-10 fields to the **end** of `FrontendBlock` (after `observer_map_lens`) and type the onboarding fields as optional presence-tracking fields with `#[serde(default)]` and `#[ts(optional = nullable)]`:
     - Indices `[0..8]` stay identical to pre-Wave-10: `outliner_pins`, `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`, `observer_last_run_speed`, `observer_auto_pause`, `observer_drawer_open`, `map_traveler_filter`, `observer_map_lens`.
     - Trailing indices `[9..12]`: `pub outliner_pins_structured: Vec<OutlinerPinDto>`, `pub focus_baselines_structured: BTreeMap<String, FocusBaselineDto>`, `#[ts(optional = nullable)] pub first_steps_dismissed: Option<bool>`, `#[ts(optional = nullable)] pub first_steps_done: Option<Vec<String>>`.
     - Update `FrontendBlock::default()` to set `first_steps_dismissed: None`, `first_steps_done: None`.
  2. In `v2/crates/sim-session/src/host_frontend.rs`:
     - `frontend_state_to_block`: emit `first_steps_dismissed: Some(state.first_steps_dismissed)` and `first_steps_done: Some(first_steps_done)`.
     - `frontend_block_to_state`: unwrap `block.first_steps_dismissed.unwrap_or(false)` and `block.first_steps_done.iter().flatten()`.
     - `merge_frontend_block`: when `block.first_steps_dismissed.is_none()`, set `next.first_steps_dismissed = existing.first_steps_dismissed`; when `block.first_steps_done.is_none()`, set `next.first_steps_done = existing.first_steps_done.clone()`.
  3. Update unit tests in `frontend_block.rs:212-235` AND add a **9-element positional `SeqDeserializer` regression test** proving pre-Wave-10 positional `FrontendBlock` arrays decode cleanly with trailing defaults. Add a `merge_frontend_block` unit test in `host_frontend.rs` verifying omitted `first_steps_*` preserve `existing` while explicit `Some(false)`/`Some(vec![])` reset them.
  4. Regenerate `FrontendBlock.ts` via `ts-rs` and rebuild `@ttd/bridge-types`.

### RC01-P1-02: `text_norm::compose_pair` 32-bit shift truncation corrupts non-BMP codepoints + combining marks
- **Merged Findings:** `[R4_N01 P1-2, R4_H01 P2-4]`
- **Root Cause:** `v2/crates/sim-core/src/text_norm.rs:432-438` computes `let key = (starter << 16) | mark;` in `u32` without checking `starter <= 0xFFFF`. Any supplementary-plane codepoint (`U+10000..=U+10FFFF`) whose low 16 bits match a Latin starter (e.g., `U+10041` or CJK Ext-B `U+20041`) followed by a combining mark (`U+0300..=U+036F`) truncates its high bits to `0x0041_0300` and corrupts the sequence into `'À'` (`U+00C0`) in both `to_nfc` and `fold`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\core\text_norm.gd:471` (`var key: int = (starter << 16) | m` uses signed 64-bit `int`, so `0x200410300` never collides with `_COMPOSE`).
- **Target Files:**
  - `v2/crates/sim-core/src/text_norm.rs:432-438`
- **Exact Fix Spec:**
  1. At the top of `compose_pair(starter: u32, mark: u32) -> Option<u32>` (`v2/crates/sim-core/src/text_norm.rs:432`), guard `if starter > 0xFFFF || mark > 0xFFFF { return None; }` before `let key = (starter << 16) | mark;`.
  2. Add unit tests in `text_norm.rs` asserting `to_nfc("\u{20041}\u{0300}") == "\u{20041}\u{0300}"`, `to_nfc("\u{10041}\u{0300}") == "\u{10041}\u{0300}"`, and `fold("\u{20041}\u{0300}") == "\u{20041}"`.

### RC01-P1-03: `cast_ratings` integrity validation omits `asset_digest`, `schema_version == 1`, and count parity vs v1
- **Merged Findings:** `[R4_N02 P1-1, R4_H02 P1-1, R4_H02 P2-6]`
- **Root Cause:** `check_cast_ratings_digest` (`v2/crates/sim-data/src/load_checks.rs:144-176`) checks only `world_history_version`, `world_data_version`, and `data_version`, completely ignoring `asset_digest` (0 consumers workspace-wide), relaxing `schema_version` to `>= 1` instead of `== 1`, and never checking `count == entries.len()` or `cast_count + beast_count == count`. (Secondary cleanup bundled from `R4_H02 P2-6`: `ingest_dao.rs:191` clones the full `dao.constants` JSON object unnecessarily — fixed in `RC01-P2-07` too; cross-crate note: `edge/sim-cli/src/rate_cast_cmd.rs:21-22` re-reads raw JSON from disk.)
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\combat\ranking\rating_service.gd:2068-2114` (`schema_version == 1`, `data_version`, `world_data_version`, `world_history_version`, `want_digest != "" && want_digest == cast_asset_digest(_gd)`).
- **Target Files:**
  - `v2/crates/sim-data/src/defs_meta.rs:146-163` (`CastRatingsDef`)
  - `v2/crates/sim-data/src/ingest_meta.rs:333-358` (`parse_cast_ratings`)
  - `v2/crates/sim-data/src/load_checks.rs:143-177` (`check_cast_ratings_digest`)
  - `v2/crates/sim-data/src/registry.rs:344-351`
  - `v2/crates/sim-data/tests/load_contracts.rs:267-303`
- **Exact Fix Spec:**
  1. Add `pub schema_version: u32` to `CastRatingsDef` (`defs_meta.rs:146`), parsed via `opt_u32(value, "schema_version")` in `parse_cast_ratings` (`ingest_meta.rs:347`).
  2. Update `check_cast_ratings_digest` (`load_checks.rs:144-176`) and its call in `registry.rs:344-351` to also verify:
     - `schema_version == 1`
     - `asset_digest.len() == 16 && asset_digest.bytes().all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'))` (non-empty 16-hex SHA-256 digest matching v1 format; if full raw-JSON `cast_asset_digest` computation is later wired into `GameData::load`, compare against it too)
     - `count as usize == entries_len` and `cast_count.saturating_add(beast_count) == count` (verified live: `1851 + 44 == 1895 == entries.len()`).
  3. Update `load_checks.rs:143` doc comment to cite `rating_service.gd:2094-2113`.
  4. Expand `mismatched_cast_ratings_digest_is_rejected` (`tests/load_contracts.rs:267-303`) with cases for `schema_version: 2`, `asset_digest: ""`, `asset_digest: "not-hex"`, and `count: 999`.

### RC01-P1-04: `ingest_story.rs` defaults omitted `"weight"` to `0.0` (zeroing 388/1,112 live story events) and mismatches v1 `StoryDef` defaults
- **Merged Findings:** `[R4_N02 P1-2]`
- **Root Cause:** Live `assets/data/events_stories.json` omits `"weight"` on **388 / 1,112** events (0 explicit zeros), expecting v1's default `1.0`. `v2/crates/sim-data/src/ingest_story.rs:81` and `:449` use `opt_f64(..., "weight") as f32` (default `0.0`), which `sim-story/src/events/convert.rs:188, 263` forwards into `gates.rs:412` (`tpl.weight > 0.0`), silently disabling all 388 story events. Additionally `ingest_story.rs:50-51` defaults `StoryDef::budget_mult` to `1.0` and `items_max` to `0` instead of v1's `1.5` and `2`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\events\event_conditions.gd:521` (`float(rec.get("weight", 1.0))`), `event_template_source.gd:570` (`float(t.get("weight", 1.0))`), `event_engine.gd:1054-1055` (`budget_mult = 1.5`, `items_max = 2`).
- **Target Files:**
  - `v2/crates/sim-data/src/ingest_story.rs:50-51, 81, 449`
  - `v2/crates/sim-data/tests/load_contracts.rs`
- **Exact Fix Spec:**
  1. In `v2/crates/sim-data/src/ingest_story.rs`:
     - Line 50: `budget_mult: opt_opt_f64(s, "budget_mult").unwrap_or(1.5) as f32,`
     - Line 51: `items_max: opt_opt_i32(s, "items_max").unwrap_or(2),`
     - Line 81 (`StoryEventDef`): `weight: opt_opt_f64(e, "weight").unwrap_or(1.0) as f32,`
     - Line 449 (`EventTemplateDef`): `weight: opt_opt_f64(value, "weight").unwrap_or(1.0) as f32,`
  2. Add a regression test in `v2/crates/sim-data/tests/load_contracts.rs` verifying `st_a7e_01_1.weight == 1.0`, zero live `story_events` have `weight == 0.0`, and an omitted `budget_mult`/`items_max` story decodes to `(1.5, 2)`.

### RC01-P1-05: `CombatStatusDef::{dur, cap}` silently collapse live JSON `null`s in `combat_engine.json` to `0.0` and `0`
- **Merged Findings:** `[R4_N02 P1-3]`
- **Root Cause:** In live `assets/data/combat_engine.json` `STATUS`, `corpse_rot` authors `"dur": null` (infinite until cleansed), and `stagnation`/`drunk` author `"cap": null` (uncapped stacks). `v2/crates/sim-data/src/ingest_combat.rs:215-216` parses them with `opt_f64` / `opt_u32`, silently collapsing `null` to `0.0` / `0`. (`sim-combat/src/compiler/constants.rs:156-176` currently bypasses `dur`/`cap` by reading `sdef.fields` directly.)
- **v1 Reference:** `assets/data/combat_engine.json` (`STATUS.{corpse_rot, stagnation, drunk}`).
- **Target Files:**
  - `v2/crates/sim-data/src/defs_combat.rs:265-275`
  - `v2/crates/sim-data/src/ingest_combat.rs:210-222`
  - `v2/crates/sim-data/tests/load_contracts.rs`
- **Exact Fix Spec:**
  1. In `v2/crates/sim-data/src/defs_combat.rs:269-271`, change `CombatStatusDef::dur` from `f64` to `Option<f64>` and `CombatStatusDef::cap` from `u32` to `Option<u32>`.
  2. In `v2/crates/sim-data/src/ingest_combat.rs:215-216`, parse via `opt_opt_f64(sv, "dur")` and `opt_opt_u32(sv, "cap")` (import from `ingest_util`).
  3. Add assertions in `v2/crates/sim-data/tests/load_contracts.rs` verifying `corpse_rot.dur.is_none()`, `corpse_rot.cap == Some(1)`, `stagnation.cap.is_none()`, and `drunk.cap.is_none()`.

### RC01-P1-06: Symlink containment bypass in `FsAssetSource::{dir_candidates, list_json_files, list_subdirs}` (+ NTFS case-sensitivity gap in `shard.rs`)
- **Merged Findings:** `[R4_N02 P1-4, R4_H02 P2-5]`
- **Root Cause:** Wave 10 added `canonicalize` + `starts_with(&canon_root)` root containment to `FsAssetSource::resolve_read_path` (`v2/crates/sim-data/src/loader.rs:181-199`), but left `dir_candidates` (`:201-216`), `list_json_files` (`:248-273`), and `list_subdirs` (`:275-299`) uncontained. Symlinked directories or `.json` files escaping the asset root are enumerated by `read_dir` (and symlinked `.json` files discovered by `discover_active_stems` subsequently fail `load_logical_stem` with `NotFound`). In addition, `v2/crates/sim-data/src/shard.rs:72, 81-89, 115` compares `IGNORED_TOP_LEVEL_DIRS` and dual-existence stems case-sensitively, bypassing guards on case-insensitive Windows NTFS (`"L10N"`, `"Foo.json"` vs `"foo/_shard_manifest.json"`).
- **v1 Reference:** N/A (v2 asset-loader sandbox & cross-platform filesystem security contract).
- **Target Files:**
  - `v2/crates/sim-data/src/loader.rs:201-299`
  - `v2/crates/sim-data/src/shard.rs:64-130`
- **Exact Fix Spec:**
  1. In `v2/crates/sim-data/src/loader.rs`:
     - Change `dir_candidates(&self, dir: &str)` to return `SimResult<Vec<(std::path::PathBuf, std::path::PathBuf)>>` of `(canon_root, canon_candidate_dir)`: for each root (`self.base_dir`, optional `self.override_dir`), canonicalize the root and candidate dir and include the pair **only** if `candidate.is_dir()` and `canon_candidate.starts_with(&canon_root)`.
     - In `list_json_files` and `list_subdirs`, canonicalize each `entry.path()` and skip any entry whose canonical path does not `starts_with(&canon_root)`.
  2. In `v2/crates/sim-data/src/shard.rs`:
     - Add helper `fn is_ignored_top_level(name: &str) -> bool { IGNORED_TOP_LEVEL_DIRS.iter().any(|d| d.eq_ignore_ascii_case(name)) }` and use it at lines 72 and 115.
     - Detect dual-existence in `discover_active_stems` (`:81-89`) by comparing `stem.to_ascii_lowercase()` across monoliths and shard dirs.

### RC01-P1-07: `Interner::intern` corrupts aliased canonical entries on key collision and silently overwrites duplicate monolith IDs
- **Merged Findings:** `[R4_N02 P1-5, R4_H02 P2-7]`
- **Root Cause:** `Interner` (`v2/crates/sim-data/src/def_id.rs:75-126`) stores canonical keys and aliases in the same `by_key: OrdMap<String, u32>` map. Calling `intern(k, val)` where `k` matches an existing alias pointing to slot `idx` overwrites `self.entries[idx]` of the unrelated canonical entry while leaving `self.keys[idx]` unchanged. Furthermore, all monolith JSON array loaders call `intern` without duplicate checking, silently applying last-writer-wins on duplicate IDs — contradicting v1 `game_data.gd:696-745`, v1 `EventDataValidator`, `Interner::alias` (first-wins), and `shard.rs:249-255` (hard error).
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\game_data.gd:696-745` (`_index`), `dao_way.gd:701`.
- **Target Files:**
  - `v2/crates/sim-data/src/def_id.rs:70-150`
  - Array ingest callers: `ingest_story.rs`, `ingest_items.rs`, `ingest_world.rs`, `ingest_dao.rs`, `ingest_meta.rs`, `ingest_domain.rs`, `ingest_social.rs`, `registry_ingest.rs`
- **Exact Fix Spec:**
  1. In `v2/crates/sim-data/src/def_id.rs`:
     - Add `aliases: OrdMap<String, u32>` beside `by_key: OrdMap<String, u32>` on `Interner<T>`.
     - `alias(&mut self, alias, id)`: return `false` if `(id.index() as usize) >= self.entries.len() || self.by_key.contains_key(&alias) || self.aliases.contains_key(&alias)`; otherwise insert into `self.aliases`.
     - `id_of(&self, key: &str)`: look up `self.by_key.get(key).or_else(|| self.aliases.get(key)).copied().map(DefId::new)`.
     - `intern`: only check `self.by_key` (never `self.aliases`) so canonical `intern` can never clobber an aliased slot; if `self.aliases.contains_key(&key)`, remove the shadowed alias (or reject in `try_intern_unique`).
     - Add `pub fn try_intern_unique(&mut self, key: String, value: T, stem: &str) -> SimResult<DefId<T>>` returning `Err(SimError::Invariant { reason: format!("duplicate id '{key}' in '{stem}'") })` when `self.by_key.contains_key(&key)`.
  2. Migrate JSON array ingest loops across `sim-data` to call `try_intern_unique` (live 88 JSONs are verified to have `0` duplicate IDs).
  3. Add unit tests in `def_id.rs` verifying (a) `intern` after `alias` with colliding name does not corrupt the original entry, and (b) `try_intern_unique` rejects duplicate keys.

### RC01-P1-08: `TraitDef::weight` collapses omitted `"weight"` to `0.0` (instead of v1 `1.0`) while stripping `"weight"` from `TraitDef::fields`
- **Merged Findings:** `[R4_N02 P1-6]`
- **Root Cause:** `v2/crates/sim-data/src/ingest_meta.rs:55, 63` omits `"weight"` from `TraitDef::fields` (`strip_doc_omit_map(t, &["id", "name", "name_vi", "weight"])`) while parsing `weight: opt_f64(t, "weight") as f32`, coercing all 114 non-personality traits (and any personality trait omitting `"weight"`) to `0.0` instead of preserving omission / v1's `1.0` default. Verified 0 external callers of `TraitDef::weight` currently exist in `v2/crates/`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\character\npc_traits.gd:355` (`pers_weights[i] = float(pe.get("weight", 1.0))`).
- **Target Files:**
  - `v2/crates/sim-data/src/defs_meta.rs` (`TraitDef::weight`)
  - `v2/crates/sim-data/src/ingest_meta.rs:55-68`
  - `v2/crates/sim-data/tests/load_contracts.rs`
- **Exact Fix Spec:**
  1. Change `TraitDef::weight` in `v2/crates/sim-data/src/defs_meta.rs` from `f32` to `Option<f32>` (preserving exact distinction between omitted weight `None` — where personality callers use `.unwrap_or(1.0)` matching v1 — and explicit `Some(0.0)`).
  2. In `v2/crates/sim-data/src/ingest_meta.rs:63`, parse via `weight: opt_opt_f64(t, "weight").map(|v| v as f32)`.
  3. Add assertion in `load_contracts.rs` verifying all 37 `personality` traits have `weight.is_some()` and all 114 non-personality traits have `weight.is_none()`.

### RC01-P1-09: `BtFateRecord::authored` written as `Some(false)` in worldgen + missing v1 `is_peak`/`is_mature`/`authored_fate`/`fate_start_share` gating
- **Merged Findings:** `[R4_H02 P1-2]`
- **Root Cause:** `records_entities.rs:36-45` and `load_contracts.rs:204-215` establish that `BtFateRecord::authored` is `Some(true)` only for authored fates and `None` (omitted) for rolled fates, matching v1. However, `v2/crates/sim-session/src/worldgen_cast_builds.rs:451-463` writes `authored: Some(false)` (setting bit 4 on `TTD2` sparse saves) and omits v1's `(is_peak || is_mature)` gate, `authored_fate(p, realm_index)` lookup, and `fate_start_share[realm_index]` fallback.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\world\cast_builds.gd:106-117`, `world_builder_cache.gd:445-492`, `progression_edges.gd:157-190`.
- **Target Files:**
  - `v2/crates/sim-session/src/worldgen_cast_builds.rs:451-463`
  - Contract reference: `v2/crates/sim-data/src/records_entities.rs:36-45`, `v2/crates/sim-session/src/save_sparse_people_nested.rs:111-141`
- **Exact Fix Spec:**
  1. In `v2/crates/sim-session/src/worldgen_cast_builds.rs:451-463`, replace the `bt_fate` block to mirror `cast_builds.gd:106-117`:
     - Compute `is_peak` (`stage == stage_count(realm_index) - 1`) and `is_mature` (`age > age_min_by_realm[realm_index] + realm_climb_years(gd, realm_index)`).
     - Gate on `(is_peak || is_mature) && rec.realm_index < 4`.
     - First check `authored_fate` from `hp.extra.get("fates")` (dict/array for `realm_index`, bool / `"will"` / `"won't"`): if present, emit `BtFateRecord { realm: Some(rec.realm_index), ok: Some(af), authored: Some(true) }`.
     - Else resolve `q_eff` from `build.fields.get("bt_fate_chance").or_else(|| hp.extra.get("bt_fate_chance"))` clamped to `0.0..=1.0`, falling back to `fate_start_share[realm_index]` from `gd.character_edges` (`progression_edges` config), and emit `BtFateRecord { realm: Some(rec.realm_index), ok: Some(f64::from(frng.randf()) < q_eff), authored: None }` (**never** `Some(false)`).

### RC01-P1-10: `TieRowDto.debt_lt` unit mismatch in `sim-api` (dimensionless favour/debt strength `0..=100` exposed as LT currency)
- **Merged Findings:** `[R4_C04 P1-2]`
- **Root Cause:** `sim_world::ties::debt_s` returns dimensionless debt/favour strength in hundredths (`0..=10_000`). `v2/crates/sim-session/src/views/story.rs:312` divides by `100.0` (yielding `0..=100` strength) and places it in `TieRowDto::debt_lt` (`v2/crates/sim-api/src/view_story.rs:91`), which `v2/apps/web/src/ui/windows/relationships/TieCard.tsx:64, 162-164` formats as Linh Thach currency (`formatLt(tie.debt_lt)`).
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\ui\windows\relationships_window.gd:1596` (displays favour badge, never LT currency); `ties.gd:9-13`.
- **Target Files:**
  - `v2/crates/sim-api/src/view_story.rs:90-92`
  - `v2/crates/sim-session/src/views/story.rs:312, 323`
  - `v2/apps/web/src/ui/windows/relationships/TieCard.tsx:64, 162-164`
  - Generated binding: `v2/packages/bridge-types/src/generated/TieRowDto.ts` + `dist/`
- **Exact Fix Spec:**
  1. Rename `TieRowDto::debt_lt` to `pub debt_strength: f64` in `v2/crates/sim-api/src/view_story.rs:91` with doc comment `/// Dimensionless favour/debt strength (`0..=100`; not currency).`.
  2. Update `v2/crates/sim-session/src/views/story.rs:312, 323` to assign `debt_strength`.
  3. Regenerate `TieRowDto.ts` via `ts-rs` and rebuild `@ttd/bridge-types`.
  4. Update `v2/apps/web/src/ui/windows/relationships/TieCard.tsx:64, 162-164` to read `tie.debt_strength` and display `formatNum(tie.debt_strength, 0)` (not `formatLt`).

### RC01-P1-11: `WorldDb::remove_person` causes Formula H conservation leak and dangling `ledger.player_id`
- **Merged Findings:** `[R4_N06 P1-1]`
- **Root Cause:** `v2/crates/sim-state/src/world_db/setters.rs:38-42` deletes a person from `self.people` and secondary indices without checking `self.ledger`. Removing an NPC with non-zero balance drops `M` without a burn (`ledger_gap() == -b`); removing the active player leaves `ledger.player_id` dangling (causing `+purse` leak on later `switch_player`); removing an escrow payer lets `release_fee` later credit an orphaned `npc_balances` slot (`ledger_gap() == -amt`). Verified only 1 caller exists (`setters.rs:213` unit test).
- **v1 Reference:** Formula H conservation invariant (`money_ledger.gd`).
- **Target Files:**
  - `v2/crates/sim-state/src/world_db/setters.rs:38-43, 213`
  - `v2/crates/sim-state/src/ledger/escrow.rs` (add `has_escrow_for_payer`)
- **Exact Fix Spec:**
  1. Add `pub fn has_escrow_for_payer(&self, payer_token: &str) -> bool` on `MoneyLedger` in `v2/crates/sim-state/src/ledger/escrow.rs`.
  2. Change `WorldDb::remove_person(&mut self, id: PersonId) -> SimResult<Option<PersonRecord>>` in `v2/crates/sim-state/src/world_db/setters.rs:38` to return `Err(SimError::Invariant { ... })` if:
     - `self.ledger.player_id() == Some(id)`,
     - `self.ledger.balance(&Holder::Npc(id)).abs() > 1e-9`, or
     - `self.ledger.has_escrow_for_payer(&id.to_string())`.
  3. Update `setters.rs:213` to `.expect("remove person")` and add unit tests verifying refusal for all 3 conditions.

### RC01-P1-12: Unchecked ghost balances on `TTD2` load / `WorldDb::audit()`, detached `Holder::Player` mutations, and unvalidated `WorldDb::switch_player(Some(missing))`
- **Merged Findings:** `[R4_N06 P1-2, R4_H06 P3-5]` *(Note: the `alloc_id` cap portion of `R4_H06 P3-5` is fixed in `RC01-P1-13`.)*
- **Root Cause:**
  1. Neither `WorldDb::audit()` (`world_db/indices.rs:38-92`) nor `decode_world_ttd2()` (`save_world.rs:155-182`) checks that `npc_balances[i] == 0.0` for indices absent from `db.people` (including slot `0` and slots `>= next_id`), or `sect_balances[i] == 0.0` for indices absent from `db.sects`, or `ledger.player_id` ↔ `people[*].is_player` parity. A crafted save with `npc_balances[people.next_id()] = 1000.0` passes load with `ledger_gap() == 0.0` and injects unminted stones when the next person is allocated.
  2. `MoneyLedger::{transfer, mint, burn, hold_fee}` accept `Holder::Player` when `self.player_id.is_none()` (Observer Mode), accumulating detached `player_balance`/`"player"` escrow that `migrate_player(None, Some(new_id))` silently grafts onto `new_id`.
  3. `WorldDb::switch_player(Some(missing_id))` (`world_db/mod.rs:586-596`) sets `ledger.player_id = Some(missing_id)` even when `missing_id` is absent from `self.people`, leaving zero `is_player == true` rows.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\economy\money_ledger.gd:75, 290, 319` (`to_is_player and player == null` refused).
- **Target Files:**
  - `v2/crates/sim-state/src/world_db/indices.rs:38-92`
  - `v2/crates/sim-session/src/save_world.rs:165-185`
  - `v2/crates/sim-state/src/ledger/mod.rs:290-465`
  - `v2/crates/sim-state/src/ledger/escrow.rs:12-47`
  - `v2/crates/sim-state/src/world_db/mod.rs:582-598`
  - All 6 `switch_player` callers: `v2/crates/sim-state/src/world_db/indices.rs:615`, `v2/crates/sim-session/src/lifecycle.rs:184, 244, 290`, `v2/crates/sim-session/src/actions/observer.rs:36`, `v2/crates/sim-session/src/actions/story_life.rs:249`
- **Exact Fix Spec:**
  1. Add `pub fn audit_ledger_parity(&self) -> SimResult<()>` on `WorldDb` (called by BOTH `WorldDb::audit()` in `world_db/indices.rs:88` and `decode_world_ttd2` in `save_world.rs:170`) checking:
     - `npc_balances` slot `0` and every `i` where `PersonId::from_u32(i as u32)` is not in `self.people` has `val == 0.0`.
     - `sect_balances` slot `0` and every `i` where `SectId::from_u32(i as u32)` is not in `self.sects` has `val == 0.0`.
     - If `self.ledger.player_id()` is `Some(pid)`: `self.people.get(pid)` is `Some(p)` with `p.is_player`, and no other person in `self.people` has `is_player`. If `None`: no person has `is_player`, `player_balance == 0.0`, and no `"player"` escrow lot exists.
  2. In `MoneyLedger::{transfer, mint, burn, hold_fee}`, reject `Holder::Player` when `self.player_id.is_none()` with `Err(SimError::Invariant { reason: "Holder::Player mutated while detached (player_id is None)".to_owned() })`. Update any unit test in `sim-state/tests/ledger_player_identity.rs` that constructs a detached ledger without setting `player_id` before testing `Holder::Player`.
  3. Change `WorldDb::switch_player(&mut self, to: Option<PersonId>) -> SimResult<()>` to verify `if let Some(id) = to { if self.people.get(id).is_none() { return Err(SimError::NotFound { kind: "person", id: id.to_string() }); } }` before clearing `is_player` or calling `migrate_player`. Update the 6 callers listed above to propagate/handle `SimResult`.

### RC01-P1-13: Off-by-one `MAX_TABLE_ID` contract between `Table` (`next_id == MAX_TABLE_ID + 1`), save validators (`check_next_id`), and uncapped `WorldDb::alloc_id`
- **Merged Findings:** `[R4_N06 P1-3, R4_N01 P3-1]` *(also resolves the `alloc_id` half of `R4_H06 P3-5`)*
- **Root Cause:** `Table::try_insert_with_id` (`v2/crates/sim-core/src/table.rs:110-125`) legally accepts `id.get() == MAX_TABLE_ID` (`16_777_216`) and advances `self.next_id` to `MAX_TABLE_ID + 1` (`16_777_217`). Both `check_next_id` helpers (`v2/crates/sim-state/src/world_db/mod.rs:169-176` and `v2/crates/sim-session/src/save_sparse.rs:267-274`) reject `next_id > MAX_TABLE_ID`, failing to reload valid full tables. Conversely, `WorldDb::alloc_id` (`v2/crates/sim-state/src/world_db/mod.rs:531-562`, 106 workspace callers) never enforces `MAX_TABLE_ID`, persisting unreloadable `next_ids > MAX_TABLE_ID + 1` and returning IDs that `upsert_*` silently drops.
- **v1 Reference:** N/A (v2 `Table` dense-slot ceiling contract).
- **Target Files:**
  - `v2/crates/sim-core/src/table.rs:11-16`
  - `v2/crates/sim-state/src/world_db/mod.rs:169-176, 531-562`
  - `v2/crates/sim-session/src/save_sparse.rs:267-274`
- **Exact Fix Spec:**
  1. Document on `MAX_TABLE_ID` (`v2/crates/sim-core/src/table.rs:15`) that `MAX_TABLE_ID + 1` is the valid exhausted-table `next_id` sentinel.
  2. Update `check_next_id` in **both** `v2/crates/sim-state/src/world_db/mod.rs:171` and `v2/crates/sim-session/src/save_sparse.rs:268` to reject `if next_id > MAX_TABLE_ID + 1` (not `> MAX_TABLE_ID`).
  3. In `WorldDb::alloc_id(&mut self, table: &str) -> u32` (`world_db/mod.rs:531-562`), keep the `u32` return type to avoid churning 106 callers: if `id > MAX_TABLE_ID`, clamp the stored floor in `self.next_ids` and the matching `Table` to `MAX_TABLE_ID + 1` and return `0` (so every `XId::from_u32(db.alloc_id(...))` cleanly yields `None` without writing an unreloadable `next_ids` entry). Also add `pub fn try_alloc_id(&mut self, table: &str) -> Option<u32>` returning `None` when exhausted.
  4. Add unit tests verifying (a) a table with `id == MAX_TABLE_ID` (`next_id == MAX_TABLE_ID + 1`) round-trips through `WorldDb` deserialize and `decode_world_sparse`, and (b) `alloc_id` returns `0` once `next_id == MAX_TABLE_ID + 1` without pushing `next_ids` past `MAX_TABLE_ID + 1`.

---

## P2 Root Causes

### RC01-P2-01: `Locale` `"en_PSEUDO"` clamped back to `"en"` by all web wire-locale adapters
- **Merged Findings:** `[R4_N01 P2-2, R4_C04 P2-2]`
- **Root Cause:** Wave 10 widened `Locale` in `v2/packages/bridge-types/src/client.ts:14` to `"en" | "vi" | "zh_CN" | "en_PSEUDO"` and allowlisted `"en_PSEUDO"` in `SettingsView::apply_patch` (`sim-api/src/settings.rs:116`) and `SimHost::with_request_locale` (`sim-session/src/host.rs:327`). However, all three frontend adapters still drop `"en_PSEUDO"` back to `"en"`, overriding host locale on every RPC and collapsing `useView` cache keys onto `"en"`.
- **v1 Reference:** `assets/data/l10n_config.json` (`en_PSEUDO` QA locale).
- **Target Files:**
  - `v2/apps/web/src/ui/shell/shared_session.ts:216-221` (`toWireLocale`)
  - `v2/apps/web/src/ui/components/window_runtime.ts:128-133` (`toWireLocale`)
  - `v2/apps/web/src/ui/windows/dao_do/dao_data_client.ts:93-101` (`activeWireLocale`)
  - `v2/apps/web/src/ui/windows/fight/game_data_loader.ts:88, 108, 125`
- **Exact Fix Spec:**
  1. In `shared_session.ts:216-221` and `window_runtime.ts:128-133`, change `if (locale === "vi" || locale === "zh_CN")` to `if (locale === "vi" || locale === "zh_CN" || locale === "en_PSEUDO") { return locale; }`.
  2. In `dao_data_client.ts:93`, widen `activeWireLocale(): Locale` to allow `"en_PSEUDO"` (prefer reusing `toWireLocale` from `shared_session.ts`).
  3. In `fight/game_data_loader.ts:88, 108, 125`, default locale from the active wire locale rather than hardcoded `"en"`.

### RC01-P2-02: `v2/crates/sim-core/tests/primitives_oracle.rs` exceeds 800-LOC soft cap (`990` LOC)
- **Merged Findings:** `[R4_N01 P2-1, R4_H01 P2-3]` *(Note: `action_vectors_oracle.rs` at 1,005 LOC from `R4_H01 P2-3` lives in `sim-session/tests/` — hand off to the `sim-session` lane.)*
- **Root Cause:** `v2/crates/sim-core/tests/primitives_oracle.rs` embeds a 303-line zero-dependency JSON parser (`lines 27-329`), pushing the file to `990` LOC (`v2_check.py --only sizes` warns because integration test files are not wrapped in `#[cfg(test)]`).
- **v1 Reference:** N/A (v2 `v2_check.py` 800-LOC soft cap).
- **Target Files:**
  - `v2/crates/sim-core/tests/primitives_oracle.rs:1-990`
  - New file: `v2/crates/sim-core/tests/common/mod.rs`
- **Exact Fix Spec:**
  1. Extract `Json`, `JsonParser`, and `load_fixture` (`primitives_oracle.rs:27-329`) into `v2/crates/sim-core/tests/common/mod.rs` (zero `Cargo.toml` changes).
  2. Import `mod common;` in `primitives_oracle.rs`, bringing both files under `700` LOC (`0` warnings in `v2_check.py --only sizes` for `sim-core`).

### RC01-P2-03: Stale gitignored `ts-rs` `bindings/` directories outside canonical `packages/bridge-types/src/generated/`
- **Merged Findings:** `[R4_H01 P2-2, R4_N01 P3-2]`
- **Root Cause:** Running `cargo test` inside individual crate subdirs instead of `v2/` bypasses `v2/.cargo/config.toml`'s `TS_RS_EXPORT_DIR = "packages/bridge-types/src/generated"`, leaving stale gitignored directories at `v2/crates/sim-core/bindings/` (3 files, stale `BreakdownStep.ts`), `v2/crates/sim-api/bindings/` (130 duplicate files), and `v2/tests/sim-oracle-tests/bindings/` (128/130 files, 7 stale diffs). Verified all 3 are gitignored (`v2/.gitignore:20`) and untracked (`git ls-files` empty).
- **v1 Reference:** N/A (v2 `ts-rs` single source of truth).
- **Target Files:**
  - Remove gitignored dirs: `v2/crates/sim-core/bindings/`, `v2/crates/sim-api/bindings/`, `v2/tests/sim-oracle-tests/bindings/`
- **Exact Fix Spec:**
  1. Remove the three untracked, gitignored `bindings/` directories (using safe non-banned directory removal, e.g., Python `shutil.rmtree` on those exact 3 paths only after confirming they are untracked) so `v2/packages/bridge-types/src/generated/` is the sole bindings tree.
  2. Always invoke `ts-rs` export from `v2/` (matching `v2_check.py:921`).

### RC01-P2-04: `L10nOverlayLoader` lacks single-segment `domain` validation, `Locale::Vi` fallback, `schema_version >= 1`, dialogue merge parity, and retains `serde_json::Value`
- **Merged Findings:** `[R4_N02 P2-1, R4_H02 P2-4]`
- **Root Cause:** `v2/crates/sim-data/src/l10n.rs:28, 109-148`:
  1. Interpolates `l10n/{}/{domain}.json` without single-segment validation on `domain` (allowing `domain = "sub/foo"`).
  2. Hardcodes fallback to `requested == Locale::ZhCn` instead of any `requested != Locale::En` (v1 `loc.gd:412` falls back to `en` for `vi` too).
  3. Never checks `schema_version >= 1` (present on all 147 live overlays).
  4. Stores raw `OrdMap<String, serde_json::Value>` on `L10nOverlay::entries`, violating `sim-data`'s zero-retained-`Value` contract (`data_val.rs:1-5`).
  5. Only `DialogueOverlays` (`sim-rules/src/text/bilingual_overlay.rs:36-46`) performs per-entry `en` fallback merge for partial `zh_CN` overlays, leaving direct `load_domain` callers unmerged.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\ui\l10n\loc.gd:405-460`.
- **Target Files:**
  - `v2/crates/sim-data/src/l10n.rs:28, 109-149`
  - Cross-crate callers to update for `DataVal`: `v2/crates/sim-rules/src/text/bilingual_overlay.rs:76-85`, `v2/crates/sim-rules/tests/rules_core_tests.rs:730-760`
- **Exact Fix Spec:**
  1. Validate `domain` as a single path segment (reject empty, `.`, `..`, or any `/`, `\`, `:`, `\0`) at the start of `fetch_overlay` (`l10n.rs:109`).
  2. Fall back to `Locale::En` whenever `requested != Locale::En` and primary file does not exist (setting `resolved = Locale::En`).
  3. Validate `val.get("schema_version").and_then(Value::as_u64).unwrap_or(0) >= 1` via `check_file_shape`.
  4. Change `L10nOverlay::entries` to `OrdMap<String, DataVal>` (`DataVal::from_json(v)` at `l10n.rs:139`), and update `overlay_to_doc` in `sim-rules/src/text/bilingual_overlay.rs:76-85` (clone `DataVal` directly instead of calling `DataVal::from_json`) and `rules_core_tests.rs:735-755`.
  5. Document on `L10nOverlayLoader::load_domain` that per-entry dialogue merge for partial `zh_CN` overlays is performed by `sim_rules::text::DialogueOverlays::load` (matching `loc.gd:415-450`), or expose a `load_merged_domain` helper if direct callers need per-key fallback.

### RC01-P2-05: `shard.rs` strictness gaps (undeclared keys, unknown merge-rule fields, empty `unique_key`, `override_dir` monolith↔sharded switching, ignored stem filtering)
- **Merged Findings:** `[R4_N02 P2-2, R4_N02 P2-3]`
- **Root Cause:**
  1. `shard.rs:191-196` defaults undeclared top-level shard keys to `MergeStrategy::Scalar` (hiding typos).
  2. `shard.rs:431-460` ignores unknown keys in object merge rules (e.g., `"uniqueKey"` typo) and ignores `"unique_key"` attached to `"scalar"`/`"merge_dict"`.
  3. `shard.rs:238-248` treats empty string `""` as a valid `unique_key` (`"s:"`).
  4. `shard.rs:64-68` does not filter `stem.is_empty()` or `IGNORED_TOP_LEVEL_DIRS` (`l10n.json`, `archive.json`) on monolith `.json` files in `discover_active_stems`.
  5. `FsAssetSource::{list_json_files, list_subdirs}` union `base_dir` and `override_dir` flatly, causing false dual-existence errors if `override_dir` overrides a monolith with a shard dir (or vice versa).
- **v1 Reference:** `docs/data-sharding-plan.md`.
- **Target Files:**
  - `v2/crates/sim-data/src/shard.rs:64-130, 191-255, 425-465`
  - `v2/crates/sim-data/src/loader.rs:100-140, 248-299`
- **Exact Fix Spec:**
  1. In `shard.rs:191-196`, reject any shard top-level key absent from `manifest.merge` unless `k == "schema_version" || k.starts_with('_')`.
  2. In `parse_merge_strategy` (`:431-460`), validate every key in `obj`: allow only `strategy`/`kind`/`type` (plus `unique_key` strictly when `kind == "concat_list"`); return `SimError::Invariant` on any unrecognized key or `unique_key` on non-`concat_list`.
  3. In `concat_list` unique-key check (`:238-248`), also reject `matches!(id_val, Value::String(s) if s.is_empty())`.
  4. In `discover_active_stems` (`:64-68`), skip `stem.is_empty()` and `is_ignored_top_level(stem)` for monolith files.
  5. Support per-root dual-existence & override precedence: add optional default method `fn list_root_layers(&self) -> Option<Vec<&dyn AssetSource>>` (or internal override-aware resolution on `FsAssetSource`) so dual-existence is rejected **within** a single root while an override root cleanly replaces a base stem's representation.

### RC01-P2-06: `parse_event_template` hardcodes 9 `EXTRA_REQ_KEYS` and silently drops `allow_dead_other` queried by `sim-story`
- **Merged Findings:** `[R4_N02 P2-4]`
- **Root Cause:** `v2/crates/sim-data/src/ingest_story.rs:423-441` copies only 9 hardcoded `"requires_*"` keys into `EventTemplateDef::extra_requires`, dropping `"allow_dead_other"`, which `v2/crates/sim-story/src/events/convert.rs:265` actively queries via `gate_flag(t, "allow_dead_other")`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\events\event_template_source.gd` (preserves full template dict keys including `allow_dead_other`).
- **Target Files:**
  - `v2/crates/sim-data/src/ingest_story.rs:422-442`
  - `v2/crates/sim-data/tests/load_contracts.rs`
- **Exact Fix Spec:**
  1. Add `"allow_dead_other"` to `EXTRA_REQ_KEYS` at `v2/crates/sim-data/src/ingest_story.rs:423-434` (or better: capture every non-null, non-`_` key not explicitly mapped onto typed fields of `EventTemplateDef` via `strip_doc_omit_map`, preventing any future gate flag drop).
  2. Add a unit test in `load_contracts.rs` asserting an event template with `"allow_dead_other": true` preserves `extra_requires.get("allow_dead_other") == Some(&DataVal::Bool(true))`.

### RC01-P2-07: `ingest_dao` skips `node_count`/`edge_count` & empty-`id` checks, uses `.lines()` instead of `.split('\n')`, clones `dao.constants`, and `dao_do_map` skips `layout_sha256`/`content_sha256` verification
- **Merged Findings:** `[R4_N02 P2-5, R4_H02 P2-1]` *(also fixes `dao.constants` clone noted in `R4_H02 P2-6`)*
- **Root Cause:**
  1. `ingest_dao` (`v2/crates/sim-data/src/ingest_dao.rs:139-176`) accepts empty `""` Way IDs (`req_str` allows `""`), never verifies `node_count as usize == nodes.len()` or `edge_count as usize == edges.len()`, and uses `.lines()` (`:235, 288`) which strips a trailing empty line (index-significant for `mod_row`/`local_id`).
  2. `parse_dao_constants` (`ingest_dao.rs:191`) unnecessarily clones the entire `constants` JSON object (`let val = Value::Object(obj.clone());`).
  3. `defs.rs:195-200` documents `map_sha256`, `layout_sha256`, and `content_sha256` as verified, yet `sim-rules/src/dao/tree.rs:408` verifies only `map_sha256`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\dao\dao_way.gd:684-701, 4090, 4106`.
- **Target Files:**
  - `v2/crates/sim-data/src/ingest_dao.rs:139-195, 235, 288`
  - `v2/crates/sim-data/src/defs.rs:195-200`
  - `v2/crates/sim-rules/src/dao/tree.rs:408`
- **Exact Fix Spec:**
  1. In `ingest_dao.rs`:
     - Reject `id.trim().is_empty()` with `SimError::Invariant`.
     - Verify `if node_count > 0 && node_count as usize != nodes.len()` and `if edge_count > 0 && edge_count as usize != edges.len()` return `SimError::Invariant`.
     - Replace `pack.lines()` with `pack.split('\n')` in `parse_dao_mods_pack` (`:235`) and `parse_dao_nodes_pack` (`:288`) (strip a single `\r` per line if CRLF: `line.strip_suffix('\r').unwrap_or(line)`).
     - In `parse_dao_constants(value: Option<&Value>)` (`:183-193`), read fields directly from `let Some(val) = value else { ... };` after checking `let Some(obj) = val.as_object() else { ... };` — deleting `Value::Object(obj.clone())`.
  2. In `v2/crates/sim-rules/src/dao/tree.rs:408`, also verify `layout_sha256` and `content_sha256` against the pinned frozen v5 SHA-256 constants from `assets/data/dao_do_map.json` (or update `defs.rs:195-200` if layout/content hashes are intentionally non-pinned).

### RC01-P2-08: Top-level JSON metadata drops & missing v1 `game_data.gd` validation/clamping (`dao_do_map`, `dao`, `world_place_lore`, `npc_agency`, `npc_emergent_arcs`, `dynamic_ages`, `ArcFamilyDef` defaults)
- **Merged Findings:** `[R4_H02 P1-3, R4_N02 P2-6, R4_N02 P3-3]`
- **Root Cause:**
  1. Live top-level keys silently dropped at ingest: `dao_do_map.{map, layout}` (`ingest_dao.rs:120-128`), `dao.baseline` (`ingest_dao.rs:134`), `world_place_lore.status` (`ingest_world.rs:608`), and `version` (`1`) on `npc_agency`, `npc_emergent_arcs`, `dynamic_ages` (`ingest_social.rs:290-381`). *(Correction to `R4_H02 P1-3`: `gd.place_lore` IS consumed at `v2/crates/sim-session/src/worldgen_topo.rs:531`.)*
  2. `ingest_social.rs:347-352` defaults `ArcFamilyDef::default_lethal_cause` to `""` instead of v1 `"duel"` (`npc_arc_engine.gd:6071`) and collapses omitted `requires_tie_or_hostility` / `allows_same_sect` booleans to `false`.
  3. `sim-data` omits v1 `game_data.gd:805-1164` load-time `version == 1` checks and numeric range validation/clamping for `npc_agency`, `npc_emergent_arcs`, and `dynamic_ages` (leaving `era_modifier_cap`, `tier_cadence_bounds`, `advance_floor`/`advance_cap`, `mortality`, `power_weights`, and `archetypes[*].modifiers` unclamped on modified/override data).
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\game_data.gd:805-1164`, `gameplay/world/npc_arc_engine.gd:6071`.
- **Target Files:**
  - `v2/crates/sim-data/src/defs.rs` (`DaoDoMapDef`, `DaoConstantsDef`), `defs_social.rs` (`ArcFamilyDef`, `NpcAgencyDef`, `NpcEmergentArcsDef`, `DynamicAgesDef`)
  - `v2/crates/sim-data/src/ingest_dao.rs:120-136`, `ingest_world.rs:608`, `ingest_social.rs:288-384`
  - `v2/crates/sim-data/src/load_checks.rs`
- **Exact Fix Spec:**
  1. Preserve `pub map: String` and `pub layout: String` on `DaoDoMapDef`; `pub baseline: String` on `DaoConstantsDef`; `pub version: u32` on `NpcAgencyDef`, `NpcEmergentArcsDef`, `DynamicAgesDef`; and record `world_place_lore.status` on `WMetaAnchors` (or document/whitelist it in `load_contracts.rs`).
  2. In `ingest_social.rs:347-352`, default empty `default_lethal_cause` to `"duel"` (`let raw = opt_str(f, "default_lethal_cause"); if raw.is_empty() { "duel".to_owned() } else { raw }`) and optionally type `requires_tie_or_hostility` / `allows_same_sect` as `Option<bool>` (check `sim-story/src/agency/arcs.rs` callers).
  3. In `load_checks.rs`, validate `version == 1` on `npc_agency`, `npc_emergent_arcs`, `dynamic_ages`, and enforce v1 `game_data.gd:805-1164` range invariants (`era_modifier_cap <= 0.20`, valid `tier_cadence_bounds`, finite/bounded `mortality` & `power_weights`).

### RC01-P2-09: Silent skip of empty-ID records and silent coercion of missing/malformed numeric IDs & fields in `sim-data` ingest helpers
- **Merged Findings:** `[R4_N02 P2-7, R4_H02 P2-2]`
- **Root Cause:**
  1. `ingest_world_continent` (`registry_ingest.rs:132-135, 188-191`) uses `opt_u32(r, "id")` / `opt_u32(p, "id")` and interns `"r0"` / `"l0"`, silently overwriting slot `0` on missing/malformed IDs; `ingest_dao_do_capabilities` (`ingest_meta.rs:367-369`) similarly coerces missing `"id"` to `"0"`.
  2. String-keyed array loaders (`ingest_story.rs:31,70,206`, `ingest_items.rs:30`, `ingest_meta.rs:49`, `ingest_domain.rs:31,179,209,243,288,325`, `ingest_social.rs:311`, `ingest_world.rs:186`) silently `continue` on empty `id` instead of returning `SimError::Invariant`.
  3. `opt_u32`/`opt_i32`/`opt_f64` (`registry_ingest.rs:394-404`, `ingest_util.rs:19`) silently coerce non-numeric types (e.g., `"42"` or `true`) or float-encoded ints (`1.0`) to `0`/`0.0`.
- **v1 Reference:** `v2/crates/sim-data/src/ingest_world.rs:32-38` (`ingest_world_provinces_full` already fails closed with `SimError::Invariant`).
- **Target Files:**
  - `v2/crates/sim-data/src/registry_ingest.rs:130-195, 353-404`
  - `v2/crates/sim-data/src/ingest_util.rs:1-40`
  - `v2/crates/sim-data/src/ingest_{story,items,meta,domain,social,world}.rs` (array ID checks)
- **Exact Fix Spec:**
  1. Add `pub(crate) fn req_non_empty_str(value: &Value, field: &str, stem: &str) -> SimResult<String>` in `registry_ingest.rs` and update `ingest_world_continent` (`regions`/`places`), `ingest_dao_do_capabilities` (`capabilities`), and all string-keyed array ingest loops to return `SimError::Invariant` on missing/empty/malformed IDs (converting infallible `ingest_*` functions that currently return `()` to `SimResult<()>`).
  2. Support exact integral float-encoded ints (`1.0`) in `req_u32` only where JSON allows float ints, and fail closed when a required numeric field is present with a non-number JSON type (e.g., string/bool/object). Live 88 JSONs are verified 100% clean.

### RC01-P2-10: `_doc` and `schema_version` metadata leak into typed `sections`/`config`/`extras` maps in `ingest_domain.rs`
- **Merged Findings:** `[R4_N02 P2-8]`
- **Root Cause:** `ingest_domain.rs:73, 131-142, 155, 232, 278, 310, 353-362` uses `json_obj_to_dataval_map(value)` or local `omit_key_map` without omitting `"schema_version"` and `"_doc"`, causing `CharacterStatLabelsDef::extras` to contain `{"schema_version": Int(1)}` on live data and polluting `CharacterAttributesDef`, `CharacterEdgesDef`, `Crafting*Def`, `TribulationRulesDef`, and `CreaturesConfigDef` config maps.
- **v1 Reference:** Consistent with `strip_doc_omit_map` already used in `ingest_{meta,world,social,items}.rs`.
- **Target Files:**
  - `v2/crates/sim-data/src/ingest_domain.rs:70-76, 131-168, 198, 224, 232, 268, 278, 310, 353-363`
  - `v2/crates/sim-data/tests/load_contracts.rs`
- **Exact Fix Spec:**
  1. Replace `json_obj_to_dataval_map(value)` and `omit_key_map` in `ingest_domain.rs` with `strip_doc_omit_map(value, &["schema_version", ...])` (keeping `"labels"`, `"precision_by_unit"`, `"precision_overrides"` omitted in `parse_character_stat_labels`, `"realms"` in `parse_cultivation_realms_meta`, `"diagrams"`/`"formations"`/`"talismans"` in crafting parsers) and delete `omit_key_map`.
  2. Assert `data.character_stat_labels.extras.is_empty()` and `!data.character_attributes.sections.contains_key("_doc")` in `load_contracts.rs`.

### RC01-P2-11: Always-empty / lossy legacy shadow fields left behind on typed `sim-data` `Def` structs
- **Merged Findings:** `[R4_N02 P1-7]` *(Downgraded P1 -> P2: zero runtime failures today; Wave 8–10 tests explicitly verified backward-compat shadows, and all active callers already read the typed replacements. Note: `PlaceLoreDef::is_new` is NOT dead/lossy — it is an intentional live-JSON boolean tested at `load_contracts.rs:249` and must be KEPT.)*
- **Root Cause:** Incremental Wave 8–10 schema fixes added lossless fields (`npc_allowed`, `art_tags_groups`, `sub_b_v_map`, `fallback_actors`, `host_dao_list`, `*_opt`) beside older lossy fields instead of replacing them: `NamedItemDef::npc` (always `""`), `CombatItemDef::art_tags` (always `[]`, dead fallback in `library_load.rs:198-199`), `InteractionVerbDef::sub_b_v` (always `0.0`, dead `+ 0.0` in `verbs.rs:181,183`), `ScriptedEventDef::fallback_actor` (truncates to `[0]`), `CombatEffectDef::host_dao` (truncates to `[0]`), `DaoDoNodeDef::pending` (0/8,066 nodes), `StaticProvinceDef::seat_kind`, `ProvinceStatsDef::{main_good, infrastructure, access}`, and `EventTemplateDef::cooldown_seasons`.
- **v1 Reference:** Live `assets/data/*.json` schemas.
- **Target Files:**
  - `v2/crates/sim-data/src/{defs.rs, defs_items.rs, defs_combat.rs, defs_social.rs, defs_story.rs, defs_world.rs}`
  - `v2/crates/sim-data/src/{ingest_items.rs, ingest_combat.rs, ingest_social.rs, ingest_story.rs, ingest_dao.rs, ingest_world.rs}`
  - Downstream cleanup callers: `v2/crates/sim-combat/src/compiler/library_load.rs:196-202`, `v2/crates/sim-story/src/interaction/verbs.rs:178-184`, `v2/crates/sim-story/src/events/convert.rs:242-246`
  - Test updates: `v2/crates/sim-data/tests/load_contracts.rs:93-125`, `v2/crates/sim-data/tests/full_85_stems_parity.rs:471`
- **Exact Fix Spec:**
  1. Delete the 10 redundant/lossy shadow fields (`NamedItemDef::npc`, `CombatItemDef::art_tags`, `InteractionVerbDef::sub_b_v`, `ScriptedEventDef::fallback_actor`, `CombatEffectDef::host_dao`, `DaoDoNodeDef::pending`, `StaticProvinceDef::seat_kind`, `ProvinceStatsDef::{main_good, infrastructure, access}`, `EventTemplateDef::cooldown_seasons`); keep `PlaceLoreDef::is_new` untouched.
  2. Simplify `library_load.rs:196-202` to `it.art_tags_groups.clone()`, `verbs.rs:178-184` to `.unwrap_or(vdef.b_v)` / `vdef.b_v`, and `convert.rs:242-246` to `t.cooldown_seasons_opt.map_or(default_cooldown, |n| i64::from(n.max(0)))`.
  3. Update `load_contracts.rs:93-125` and `full_85_stems_parity.rs:471` to assert directly on `fallback_actors`, `cooldown_seasons_opt`, `npc_allowed`, and `host_dao_list`.

### RC01-P2-12: `combat_effects.json` uses verb `"cull"` absent from `combat_engine.json` `ACTIONS` SSOT list
- **Merged Findings:** `[R4_H02 P2-3]`
- **Root Cause:** Live `assets/data/combat_effects.json` (`eff:A Thousand Deaths Behind You`) emits verb `"cull"`, which `sim-combat` recognizes (`vocab.rs:296`, `enums.rs:194`), yet `"cull"` is absent from `assets/data/combat_engine.json` `ACTIONS` (`39` entries) and `sim-data` has no cross-check between `combat_effects` verbs and `combat_engine.actions`.
- **v1 Reference:** `assets/data/combat_engine.json` (`ACTIONS`), `v2/crates/sim-combat/src/types/enums.rs:194`.
- **Target Files:**
  - `assets/data/combat_engine.json` *(requires data-lane sign-off if editing live `assets/data/`)*
  - `v2/crates/sim-data/tests/load_contracts.rs`
- **Exact Fix Spec:**
  1. Coordinate adding `"cull"` to `assets/data/combat_engine.json` `ACTIONS` (or explicitly allowlisting `"cull"` until data-sync), and add a contract test in `v2/crates/sim-data/tests/load_contracts.rs` verifying every action verb referenced by `combat_effects` exists in `combat_engine.actions`.

### RC01-P2-13: `hydrate_godot.rs:397-398` synthesizes 4,941 phantom `Some(CopingTraitRecord { id: "" })` entries on `y200_prestate.json`
- **Merged Findings:** `[R4_N06 P2-1]`
- **Root Cause:** In v1, NPCs with no coping trait compact `"coping": {}` into `_nm` bit 5 (`1 << 5 = 32`; **4,941 / 5,350** people in `y200_prestate.json`). `v2/crates/sim-state/src/hydrate_godot.rs:397-398` re-inserts `"coping": {}`, which `serde_json` decodes into `NpcTraitsRecord::coping = Some(CopingTraitRecord { id: "", expires: 0, refreshes: 0, hardened: false })` instead of `None`, bloating every `TTD2` save with 4,941 bogus structs and breaking any `coping.is_some()` check.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\world\world_db.gd:8968-8969`.
- **Target Files:**
  - `v2/crates/sim-state/src/hydrate_godot.rs:390-401`
  - `v2/crates/sim-state/tests/import_and_ledger.rs`
- **Exact Fix Spec:**
  1. Delete lines 397-398 (`if (nm & (1i64 << 5)) != 0 ... nt.insert("coping", Value::Object(Map::new()))`) so bit 5 leaves `"coping"` absent (`None`).
  2. Also strip `"coping"` when already present as an empty JSON object (`nt.get("coping").and_then(Value::as_object).is_some_and(Map::is_empty)`) so uncompacted v1 JSON saves decode identically to `None`.
  3. Add an assertion in `v2/crates/sim-state/tests/import_and_ledger.rs` that `y200_prestate.json` imports with exactly `134` people having `nt.coping.is_some()` and `0` having `CopingTraitRecord { id: "" }`.

### RC01-P2-14: Missing `record.id == map_key` and `player_id` existence validation in `import_json.rs` / `import_tables.rs`
- **Merged Findings:** `[R4_N06 P2-2]`
- **Root Cause:** `import_tables.rs` never verifies that each decoded record's `"id"` matches its table map key (all 22 tables in live `y200_prestate.json` verified 100% matching!), and `import_json.rs:163-174` never verifies that a non-empty `player_id` actually exists in `db.people`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\session\session_persistence.gd:267-270, 416-418`.
- **Target Files:**
  - `v2/crates/sim-state/src/import_tables.rs:88-495`
  - `v2/crates/sim-state/src/import_json.rs:163-255`
  - `v2/crates/sim-state/tests/import_and_ledger.rs:424-475`
- **Exact Fix Spec:**
  1. In `import_tables.rs`, verify `!rec.id.is_empty() && rec.id == key` on every typed table row (people, sects, items, places, regions, provinces, ties, events, auctions, ratings, standing, markets, quests, quest_boards, quest_meta, great_projects, event_flags, event_followups, event_stories, event_meta), returning `Err(SimError::SaveCorrupt { reason: format!("{table}[{key}].id '{}' does not match key '{key}'", rec.id) })`.
  2. In `import_json.rs`, right after `import_people`, verify `if let Some(pid) = player_id_parsed { if db.people.get(pid).is_none() { return Err(SimError::SaveCorrupt { reason: format!("player_id '{pid}' not found in db.tables.people") }); } }`.
  3. Update synthetic test helper `import_tables` in `v2/crates/sim-state/tests/import_and_ledger.rs:424` to use `"player_id": ""` (detached) so synthetic minimal-table tests without `p1` stay valid, and add negative tests for mismatched `rec.id` and dangling `player_id`.

### RC01-P2-15: `hydrate_godot.rs` fails open on corrupt compaction pool refs, omits `_restore_dead_legend_header`, and misroutes negative `life_ledger` `arr[2]`
- **Merged Findings:** `[R4_N06 P2-3, R4_H06 P2-2, R4_N06 P3-4]`
- **Root Cause:**
  1. `extract_pools` (`_s`), `hydrate_event` (`_ty`..`_rf_i`), `hydrate_item` (`_cp`, `_ad`, `_tref`), and `hydrate_person_techs` (`def_ref`, `_ab`, `_bn`, `_nm`, bare integer layer) silently remove compaction sentinel keys and swallow out-of-range indices, wrong JSON types, or dangling pool keys — bypassing `audit_unknown_keys` and importing hollowed-out records.
  2. `restore_dead_stub_defaults` (`:594-612`) omits v1's `_restore_dead_legend_header` (`world_db.gd:3158-3204`, `8641`) for `cast_compacted` dead legends (mirroring `sect_id`/`last_sect_id`, `sect_rank`/`last_sect_rank`, clearing low `authored_rank`, lifting `life_ledger` hints).
  3. `hydrate_life_ledger` (`:640`) branches on `val_to_usize(arr[2])`, routing negative integers into the string-kind column layout (`other_id` at index 3) instead of matching v1's numeric layout (`world_db.gd:8926`).
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\world\world_db.gd:3158-3204, 8229-8272, 8641, 8926`.
- **Target Files:**
  - `v2/crates/sim-state/src/hydrate_godot.rs` (currently **775 LOC** — **MUST split first!**)
  - `v2/crates/sim-state/src/import_json.rs:176`, `v2/crates/sim-state/src/import_tables.rs:160, 355`
- **Exact Fix Spec:**
  1. **Split `hydrate_godot.rs` first** into `v2/crates/sim-state/src/hydrate_godot/mod.rs` (pools, items, events, shared helpers) and `v2/crates/sim-state/src/hydrate_godot/person.rs` (`hydrate_person`, `restore_dead_stub_defaults`, `restore_dead_legend_header`, `hydrate_memories`, `hydrate_life_ledger`, `hydrate_person_techs`) so both files stay `< 500` LOC.
  2. Change `extract_pools`, `hydrate_event`, `hydrate_item`, and `hydrate_person_techs` to return `SimResult<...>`. Whenever a compaction sentinel key (`_s`, `_cp`, `_ad`, `_tref`, `def_ref`, `_ab`, `_bn`, `_nm`, `_ty`, `_tk`, `_pr`, `_dk`, `_df`, `_hk`, `_oc`, `_tt`, `_tp_i`, `_rf_i`) is present, require valid type and in-bounds/present pool target or return `Err(SimError::SaveCorrupt { ... })`.
  3. Port `_restore_dead_legend_header` (`world_db.gd:3158-3204`) for `cast_compacted` dead records (coordinate `milestone_founded_clan` / `signature_forged_item_name` with `RC01-P2-18`).
  4. In `hydrate_life_ledger`, branch on `val_to_i64(arr[2].clone())`: reject negative integers with `SaveCorrupt` (or format via v1's integer-kind layout without misaligning columns).
  5. Add unit tests covering dangling `_cp`/`_ad`/`_tref`/`def_ref`/`_ty`, `cast_compacted` legend header restoration, and negative `life_ledger` `arr[2]`.

### RC01-P2-16: `WorldDb::by_clan` semantics diverge from v1 `world_db.gd:5256-5325`
- **Merged Findings:** `[R4_N06 P2-4]`
- **Root Cause:** v1 `_clan_ix` indexes **only living, non-player, non-beast** people under `clan_id.strip_edges().to_lower()`, detaching on death/player-switch. v2 `WorldDb::by_clan` (`world_db/indices.rs:101-106`, `setters.rs:9-34`, `world_db/mod.rs:285-296, 360-366`) indexes dead people, the active player, and beasts under raw unnormalized `clan_id` and does not detach on `set_person_alive(..., false)`. Verified 0 external callers exist in `v2/crates/`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\world\world_db.gd:5256-5325` (`clan_members_of`, `_build_clan_index`, `_clan_update_person`).
- **Target Files:**
  - `v2/crates/sim-state/src/world_db/indices.rs:101-210`
  - `v2/crates/sim-state/src/world_db/setters.rs:9-35, 165-178`
  - `v2/crates/sim-state/src/world_db/mod.rs:285-296, 360-366, 582-598`
- **Exact Fix Spec:**
  1. Add helper `fn normalized_clan_key(p: &PersonRecord) -> Option<String>` returning `Some(c.trim().to_ascii_lowercase())` **iff** `p.alive && !p.is_player && p.is_beast != Some(true)` and `!c.trim().is_empty()`.
  2. Use `normalized_clan_key` in `compute_indices`, `attach_person_indices`, `detach_person_indices`, `set_person_clan`, `set_person_alive`, and `switch_player` (detaching the new player from `by_clan` and re-attaching the old living non-beast player).
  3. Normalize lookup key in `WorldDb::by_clan(&self, clan_id: &str)` via `clan_id.trim().to_ascii_lowercase()`.
  4. Update `setters.rs:165-178` unit test to assert dead/player/beast exclusion and case/whitespace normalization.

### RC01-P2-17: Tag-2 / Tag-3 `WorldDb` decoders skip `apply_next_id_floors` and silently overwrite duplicate table IDs
- **Merged Findings:** `[R4_N06 P2-5]`
- **Root Cause:**
  1. Neither `WorldDb::deserialize` (`world_db/mod.rs:711-741`) nor `decode_world_sparse` (`save_sparse.rs:566-573`) calls `apply_next_id_floors(&mut db)` (unlike `import_json.rs:254`), allowing `db.<table>.alloc(...)` to issue IDs below `db.next_ids[table]`.
  2. Neither `TableEntriesSeed` (`world_db/mod.rs:88-93`), `fill_table` (`save_sparse.rs:279-283`), nor the 6 inline sparse decode loops (`save_sparse.rs:447-508`) checks `table.contains_key(id)` before `try_insert_with_id`, silently overwriting duplicate table IDs in corrupt saves.
- **v1 Reference:** `v2/crates/sim-state/src/import_json.rs:254` (`apply_next_id_floors`).
- **Target Files:**
  - `v2/crates/sim-state/src/world_db/mod.rs:84-96, 711-743`
  - `v2/crates/sim-state/src/import_json.rs:254` (promote `apply_next_id_floors` to `WorldDb::apply_next_id_floors`)
  - `v2/crates/sim-session/src/save_sparse.rs:276-287, 443-512, 566-575`
- **Exact Fix Spec:**
  1. Move `apply_next_id_floors` onto `pub fn apply_next_id_floors(&mut self)` on `WorldDb` (`world_db/mod.rs`), and call it in `import_json.rs:254`, `WorldDb::deserialize` (`world_db/mod.rs:738`), and `decode_world_sparse` (`save_sparse.rs:572`).
  2. Before every `try_insert_with_id(id, ...)` in `TableEntriesSeed` (`world_db/mod.rs:90`), `fill_table` (`save_sparse.rs:280`), and all 6 inline sparse table loops (`save_sparse.rs:447-508`), check `if table.contains_key(id) { return Err(...); }` rejecting duplicate IDs with `SaveCorrupt`.
  3. Add unit/adversarial tests for duplicate table IDs in tag-2 and tag-3 saves and for `next_ids` floor propagation on reload.

### RC01-P2-18: `import_keys.rs` / `PersonRecord` / `WorldNamedRecords` / `hydrate_godot.rs` omit 7 conditional v1 player keys, 2 dead-legend keys, `w_codex`/`w_lives`, and legacy `_tech_pool`
- **Merged Findings:** `[R4_H06 P2-1]`
- **Root Cause:** Although `y200_prestate.json` contains 0 occurrences of these keys, later v1 player saves can emit:
  - 7 conditional player keys (`character.gd:484-513`): `gp_access_toggles`, `bonus_mastery_points`, `avatar_way_id`, `prep_choice_presets`, `stored_jade_art`, `si_chosen_tag`, `former_sect_id`.
  - 2 dead-legend keys (`world_db.gd:3158-3176`): `milestone_founded_clan`, `signature_forged_item_name`.
  - 2 protected world keys (`world_db.gd:4387`): `w_codex`, `w_lives`.
  - Legacy `_tech_pool` array compaction (`world_db.gd:8389-8400`).
  Any v1 save carrying any of them fails `import_godot_json_save` with `unconsumed save path(s)`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\character\character.gd:484-513`, `gameplay/world/world_db.gd:3158-3176, 4387, 8389-8400`.
- **Target Files:**
  - `v2/crates/sim-data/src/records_entities.rs` (`PersonRecord`; currently `745` LOC — split sub-records into `records_entities_person_aux.rs` to stay `<= 780`!)
  - `v2/crates/sim-data/src/records_world_aux.rs` (`WorldNamedRecords`)
  - `v2/crates/sim-state/src/import_keys.rs:76-260` (`PERSON_KEYS`)
  - `v2/crates/sim-state/src/import_tables.rs:565-593` (`import_world_named`)
  - `v2/crates/sim-state/src/hydrate_godot/mod.rs` (`extract_pools` for `_tech_pool`)
  - `v2/crates/sim-session/src/save_sparse_people.rs` (append field indices `168..=176`; well below `u8::MAX = 255`)
  - `v2/crates/sim-session/src/save_sparse_world.rs` (append `w_codex`, `w_lives` bits/fields)
- **Exact Fix Spec:**
  1. Split auxiliary sub-structs (`BtFateRecord`..`NpcTraitsRecord`) out of `v2/crates/sim-data/src/records_entities.rs` if needed so `records_entities.rs` stays well below `780` LOC, then add the 9 optional `#[serde(default, skip_serializing_if = "Option::is_none")]` fields to `PersonRecord`: `gp_access_toggles: Option<Value>`, `bonus_mastery_points: Option<i64>`, `avatar_way_id: Option<String>`, `prep_choice_presets: Option<Value>`, `stored_jade_art: Option<String>`, `si_chosen_tag: Option<String>`, `former_sect_id: Option<String>`, `milestone_founded_clan: Option<bool>`, `signature_forged_item_name: Option<String>`.
  2. Add those 9 keys to `PERSON_KEYS` in `import_keys.rs` and append them at trailing sparse indices `168..=176` in `save_sparse_people.rs` (100% backwards-compatible with existing tag-3 saves).
  3. Add `w_codex: Option<OrdMap<String, Value>>` and `w_lives: Option<OrdMap<String, Value>>` to `WorldNamedRecords`, match them in `import_world_named` (`import_tables.rs:568`), and append them to `put_world_named`/`read_world_named` in `save_sparse_world.rs` using trailing mask bits (preserving compatibility with existing tag-3 saves — check `u16` mask bit count before editing!).
  4. Handle legacy `_tech_pool` in `extract_pools` (`hydrate_godot`) matching `world_db.gd:8389-8400`, failing closed on non-array `_tech_pool`.
  5. Add a synthetic v1 import + `TTD2` sparse round-trip test exercising all 11 keys and `_tech_pool`.

### RC01-P2-19: Fail-open `f64::NAN.max(0.0) == 0.0` reserve floor drop in `MoneyLedger`
- **Merged Findings:** `[R4_H06 P2-3, R4_N06 P3-2]`
- **Root Cause:** Rust's `f64::max` implements IEEE-754 `maxNum`, where `f64::NAN.max(0.0) == 0.0`.
  - In `MoneyLedger::transfer_above_floor` (`v2/crates/sim-state/src/ledger/batch.rs:20`), passing `floor = f64::NAN` collapses the reserve floor to `0.0` and drains the entire balance (inconsistent with `settle_npc_baskets_and_stones_batch` at `batch.rs:119-123`, which maps non-finite floors to `f64::INFINITY`).
  - In `MoneyLedger::set_pool_reserve_floor` (`v2/crates/sim-state/src/ledger/mod.rs:627-629`), passing `f64::NAN` silently stores `0.0` instead of letting `check_finite()` reject it (whereas `f64::INFINITY` is stored and caught by `ledger_player_identity.rs:254`).
- **v1 Reference:** Fail-closed financial guard (stronger than v1 `money_ledger.gd:104`; aligns with `batch.rs:119-123` and `ledger_player_identity.rs:254`).
- **Target Files:**
  - `v2/crates/sim-state/src/ledger/batch.rs:15-25`
  - `v2/crates/sim-state/src/ledger/mod.rs:625-630`
- **Exact Fix Spec:**
  1. In `transfer_above_floor` (`batch.rs:17-20`), fail closed on non-finite floor: `if !raw_amount.is_finite() || raw_amount <= 0.0 || !floor.is_finite() { return Ok(0.0); }`.
  2. In `set_pool_reserve_floor` (`ledger/mod.rs:627-629`), write `let clamped = if floor.is_finite() { floor.max(0.0) } else { floor }; self.pool_reserve_floors.insert(key, clamped);` so `NaN` is preserved and caught by `check_finite()` identically to `INFINITY`.
  3. Add unit tests for `floor = f64::NAN` on both methods.

---

## P3 Root Causes

### RC01-P3-01: Unused `SimPortRequest` / `SimPortResponse` types in `bridge-types/src/client.ts` drifted behind `port_protocol.ts`
- **Merged Findings:** `[R4_N01 P3-3]`
- **Root Cause:** `v2/packages/bridge-types/src/client.ts:62-92` (re-exported in `index.ts:153-154`) defines stale `SimPortRequest`/`SimPortResponse` unions lacking `cancel`, `step-progress`, `bytes`, and `steps`; `v2/apps/web/src/client/port_protocol.ts:24-95` bypasses them with `SimPortWireRequest`/`SimPortWireResponse`. Verified 0 external references to `SimPortRequest`/`SimPortResponse`.
- **v1 Reference:** N/A (v2 transport types).
- **Target Files:**
  - `v2/packages/bridge-types/src/client.ts:62-92`
  - `v2/packages/bridge-types/src/index.ts:153-154`
- **Exact Fix Spec:** Remove the unused `SimPortRequest` and `SimPortResponse` exports from `client.ts:62-92` and `index.ts:153-154` (or replace them with the exact `port_protocol.ts:24-95` wire types and have `port_protocol.ts` re-export them) and rebuild `@ttd/bridge-types`.

### RC01-P3-02: `SettingsModal` `tooltip_depth_max` slider `max={8}` disagrees with `SettingsView::apply_patch` clamp `1..=5`
- **Merged Findings:** `[R4_N01 P3-4]`
- **Root Cause:** `v2/crates/sim-api/src/settings.rs:159` clamps `tooltip_depth_max` to `1..=5` (matching v1 and ADR-0005), while `v2/apps/web/src/ui/settings/SettingsModal.tsx:398` renders `max={8}`, causing drags to `6..8` to snap back to `5`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\ui\tooltip\tooltip_chain.gd:23` (`var depth_max: int = 5`).
- **Target Files:**
  - `v2/apps/web/src/ui/settings/SettingsModal.tsx:398`
- **Exact Fix Spec:** Change `max={8}` to `max={5}` in `v2/apps/web/src/ui/settings/SettingsModal.tsx:398`.

### RC01-P3-03: `ViewReq::MapSnapshot { lens }` doc/contract divergence & missing `observer_map_lens` allowlist in `host_frontend.rs`
- **Merged Findings:** `[R4_H01 P3-1]`
- **Root Cause:** `v2/crates/sim-api/src/view.rs:51` documents 4 map lenses, `v2/crates/sim-session/src/host_views.rs` handles 4, `v2/apps/web/src/ui/hud/MapLensPopover.tsx` exposes 9 lenses with different slugs, v1 `map_save_coordinator.gd` validates 10, and `v2/crates/sim-session/src/host_frontend.rs:227` stores `observer_map_lens` without allowlist validation (unlike `observer_last_run_speed` and `observer_auto_pause.preset`).
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\ui\greybox\map_save_coordinator.gd` (`MAP_LENSES`, `parse_frontend_block`).
- **Target Files:**
  - `v2/crates/sim-api/src/view.rs:51`
  - `v2/crates/sim-session/src/host_frontend.rs:227`
- **Exact Fix Spec:** Define a shared canonical v2 lens allowlist constant matching the live map renderer & `MapLensPopover.tsx` (plus legacy v1 aliases mapped cleanly), validate `block.observer_map_lens` against it in `host_frontend.rs:227` (falling back to `"sect_realms"`), and update the doc comment at `view.rs:51`.

### RC01-P3-04: Duplicate `Command::SetFrontendBlock` / `Command::UpdateFrontend` variants & undocumented `FrontendBlock` pin/baseline precedence
- **Merged Findings:** `[R4_H01 P3-3, R4_H01 P3-6]`
- **Root Cause:** `v2/crates/sim-api/src/command.rs:49` (`SetFrontendBlock`) and `:66` (`UpdateFrontend`) dispatch identically in `host_commands.rs:48` with inconsistent doc comments. Separately, `FrontendBlock` (`frontend_block.rs:154-160`) does not document the precedence implemented in `host_frontend.rs:140-163` (non-empty `outliner_pins` filters `outliner_pins_structured`; `focus_baselines_structured` overwrites `focus_baselines` on matching keys).
- **v1 Reference:** ADR-0007 (`FrontendBlock`).
- **Target Files:**
  - `v2/crates/sim-api/src/command.rs:48-70`
  - `v2/crates/sim-api/src/frontend_block.rs:150-165`
- **Exact Fix Spec:**
  1. Document on `Command::SetFrontendBlock` that it is a legacy alias for `Command::UpdateFrontend` (also leaving `sim_hash` unchanged) — keep both variants wired for backwards compatibility until callers consolidate.
  2. Document the exact dual-field precedence rules for `outliner_pins`/`outliner_pins_structured` and `focus_baselines`/`focus_baselines_structured` on `FrontendBlock`.

### RC01-P3-05: `Breakdown::add_modifiers_sorted` breaks same-label ties by `f64::to_bits()` instead of `f64::total_cmp()`
- **Merged Findings:** `[R4_H01 P3-4]`
- **Root Cause:** `v2/crates/sim-core/src/breakdown.rs:234` sorts duplicate-label modifiers via `a.1.to_bits().cmp(&b.1.to_bits())`, which is deterministic but orders negative numbers *after* positive numbers in reverse magnitude (`+1.0 < +10.0 < -0.0 < -1.0 < -10.0`).
- **v1 Reference:** Deterministic total order (`f64::total_cmp` is IEEE-754 totalOrder, cross-platform, permutation-invariant, and numerically intuitive).
- **Target Files:**
  - `v2/crates/sim-core/src/breakdown.rs:234`
- **Exact Fix Spec:** Replace `a.1.to_bits().cmp(&b.1.to_bits())` with `a.1.total_cmp(&b.1)` at `breakdown.rs:234` and add a duplicate-label test verifying `-10.0 < -1.0 < +1.0 < +10.0`.

### RC01-P3-06: `EventStore::expire_flags` expires non-`"flag"` (`"var"`) records
- **Merged Findings:** `[R4_N06 P3-1]`
- **Root Cause:** `v2/crates/sim-state/src/events.rs:51-65` deletes any record in `event_flags` with `0 <= expires_season <= current_season` without checking `rec.kind == "flag"` (or empty legacy kind), wrongly expiring `"var"` entries carrying `expires_season: Some(0)`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\events\event_store.gd:209` (`if str(rec.get("kind", "")) != "flag": continue`).
- **Target Files:**
  - `v2/crates/sim-state/src/events.rs:51-65`
- **Exact Fix Spec:** In `EventStore::expire_flags` (`events.rs:55-60`), guard `if rec.kind != "flag" && !rec.kind.is_empty() { return None; }` before checking `rec.expires_season`, and add a unit test verifying a `"var"` record with `expires_season: Some(0)` survives `expire_flags`.

### RC01-P3-07: Tag-3 `save_sparse*.rs` & `save.rs` decoder hardening (non-finite typed `f64`, reserved bitmask bits, `hook_dirty_people` bound, duplicate `decode_base64`)
- **Merged Findings:** `[R4_N06 P3-3, R4_H06 P3-6]`
- **Root Cause:**
  1. `Reader::f64()` (`save_sparse_io_reader.rs:110-120`) accepts `NaN`/`±Inf` into typed struct fields (whereas `V_F64` at `:205-208` rejects non-finite floats).
  2. Bitmask readers in `save_sparse_people_nested.rs` (`read_bond:99` unused `0xf8`, `read_bt_fate:134` `0xf8`, `read_diagram:185,198` `0xe0`/`0xfc`, `read_npc_traits:335` `0xfc00`) and `save_sparse_world.rs` (`read_place_local:159` `0x80`, `read_rating_batch:580` `0xf8`) ignore unknown upper bits. *(Note: `read_techniques` at `save_sparse_io_reader.rs:365` uses all 8 bits `1..=128`, so it has no reserved bits.)*
  3. `save_sparse.rs:537` does not validate `hook_dirty_people` IDs against `MAX_TABLE_ID`.
  4. `v2/crates/sim-session/src/save.rs:300-354` duplicates `decode_base64` without `sim_state::base64::decode_base64`'s canonical non-zero padding-bit rejection (`sim-state/src/base64.rs:39-41`).
  *(Note: `vec_val`/`ordmap_val` per-field depth reset and `-0.0`/`+0.0` tech-def dedup from `R4_H06 P3-6` are benign and need no change.)*
- **v1 Reference:** N/A (v2 `TTD2` fuzz hardening).
- **Target Files:**
  - `v2/crates/sim-session/src/save_sparse_io_reader.rs:110-120`
  - `v2/crates/sim-session/src/save_sparse_people_nested.rs:99, 134, 185, 198, 335`
  - `v2/crates/sim-session/src/save_sparse_world.rs:159, 580`
  - `v2/crates/sim-session/src/save_sparse.rs:535-542`
  - `v2/crates/sim-session/src/save.rs:300-354`
- **Exact Fix Spec:**
  1. In `Reader::f64()` (`save_sparse_io_reader.rs:110-120`), reject `!val.is_finite()` with `Err(corrupt("non-finite f64 in sparse payload"))`.
  2. Reject reserved upper bits (`if (m & !ALLOWED) != 0 { return Err(corrupt("unknown bitmask flags")); }`) in `read_bond` (`0x07`), `read_bt_fate` (`0x07`), `read_diagram` (`0x1f`, slot `0x03`), `read_npc_traits` (`0x03ff`), `read_place_local` (`0x7f`), and `read_rating_batch` (`0x07`).
  3. In `save_sparse.rs:537`, reject `pid.get() > MAX_TABLE_ID` on `hook_dirty_people`.
  4. Replace the duplicated decoder in `save.rs:300-354` by delegating `decode_base64` to `sim_state::base64::decode_base64` (export `decode_base64` from `sim-state/src/lib.rs` if crate-private).

### RC01-P3-08: `import_tables.rs` minor hardening (`hydrate_world_ledgers_eras` bounds/null handling & `import_money_table` sub-key audit)
- **Merged Findings:** `[R4_H06 P3-1, R4_H06 P3-2]`
- **Root Cause:**
  1. `hydrate_world_ledgers_eras` (`import_tables.rs:600-609`) omits the `[i64::MIN, 2^63)` float-to-`i64` range check used in `hydrate_godot.rs:766` and stringifies `Value::Null` as `"null"` instead of `""`.
  2. `import_money_table` (`import_tables.rs:35-77`) does not audit unknown sub-keys inside `pool:*`, `stash:*`, `m_books`, or `m_stipends` into `unconsumed`.
- **v1 Reference:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\world\world_db.gd:7685-7715`.
- **Target Files:**
  - `v2/crates/sim-state/src/import_tables.rs:35-77, 600-615`
- **Exact Fix Spec:**
  1. In `hydrate_world_ledgers_eras` (`import_tables.rs:600-609`), add `*f >= (i64::MIN as f64) && *f < 9_223_372_036_854_775_808.0` to `as_int`, and map `Value::Null => String::new()` in `as_str_owned`.
  2. In `import_money_table` (`import_tables.rs:48-70`), audit unknown keys inside `pool:*`/`stash:*` (allowlist `&["id", "balance"]`), `m_books` (`&["id", "season_start_m", "player_net", "minted", "burned", "moved"]`), and `m_stipends` (`&["id", "by_sect"]`) into `unconsumed` (check `y200_prestate.json` `money` keys first so 0 valid keys are flagged).

### RC01-P3-09: `MoneyLedger` defensive book-sign, `release_fee` negative-hold, and `settle_npc_baskets_and_stones_batch` player-branch hardening
- **Merged Findings:** `[R4_H06 P3-3, R4_H06 P3-4]`
- **Root Cause:**
  1. `check_finite()` (`ledger/mod.rs:509-518`) checks `minted`/`burned`/`moved`/`stipends_by_sect` for finiteness but not `>= -NEGATIVE_BALANCE_TOLERANCE`.
  2. `release_fee` (`ledger/escrow.rs:51-73`) does not reject `hold.whole_stones < 0` on direct calls against an unaudited ledger.
  3. `settle_npc_baskets_and_stones_batch` (`ledger/batch.rs:147, 157, 162`) player branch computes `burned_want` using `(excess - spend)` rather than `(excess - moved)` (slight under-burn when `cost` is fractional because player `transfer` floors `paid` at `ledger/mod.rs:308`).
- **v1 Reference:** `money_ledger.gd` non-negative counters and integer player flows.
- **Target Files:**
  - `v2/crates/sim-state/src/ledger/mod.rs:509-520`
  - `v2/crates/sim-state/src/ledger/escrow.rs:51-62`
  - `v2/crates/sim-state/src/ledger/batch.rs:155-160`
- **Exact Fix Spec:**
  1. In `check_finite()` (`ledger/mod.rs:509-518`), use the `balance` closure (`finite && >= -NEGATIVE_BALANCE_TOLERANCE`) for `minted`, `burned`, `moved`, and `stipends_by_sect`.
  2. In `release_fee` (`escrow.rs:51-62`), reject `if hold.whole_stones < 0` with `SimError::Invariant` before removing/crediting.
  3. In `batch.rs:157`, replace `(excess - spend).max(0.0)` with `(excess - moved).max(0.0)`.

### RC01-P3-10: `sim-data` / `sim-state` stale doc comments, `DataVal::Map` key-order doc mismatch, private `registry_ingest` helpers, redundant `GameData` counters & test hygiene
- **Merged Findings:** `[R4_N02 P3-1, R4_N02 P3-2, R4_H02 P3-1, R4_H02 P3-2, R4_H02 P3-4, R4_H06 P3-8]`
- **Root Cause:** Accumulated doc/housekeeping drift across Wave 8–10:
  1. `v2/crates/sim-data/src/data_val.rs:26` claims `DataVal::Map` preserves JSON insertion order, whereas `v2/Cargo.toml:25` declares `serde_json` without `preserve_order` (alphabetically sorting all parsed object keys via `BTreeMap`).
  2. `v2/crates/sim-data/src/registry_ingest.rs:330-404` declares 9 crate-private helpers `pub fn` without `///` doc comments.
  3. `GameData::cast_ratings_count` (`registry.rs:168`) and `history_people_count` (`:170`) duplicate `.len()` (tested only in `loader_and_assets.rs:48-49`); `Interner::key_of` (`def_id.rs:135`) has 0 callers; 11 unread top-level `GameData` registries remain for future milestones (`dao_prep_choices`, `clans`, `glossary_meta`, `cast_ratings`, `land_element_means`, `world_map_config`, `npc_relationships`, `session_advisor`, `combat_reference_fighters`, `l10n_config`, `presentation`).
  4. Stale numeric counts in doc comments: `defs_items.rs` (`passives`: 257 key-present / 256 non-empty), `records_world_aux.rs:339` (12 -> 13 named + `extras`), `records_entities.rs:305,310` (164 -> 167 + `extras`, or 176 after `RC01-P2-18`), `records_entities_item_sect.rs:9-12,168-173` (72/60 -> 75/61 + `extras`), `import_keys.rs` (`FRONTEND_KEYS` 9->12, `PERSON_KEYS` 165->167/176, `ITEM_KEYS` 72->75, `SECT_KEYS` 60->61, `PLACE_KEYS` 57->58), `session_state.rs:194` (39->40 incl. `frontend`), `world_db/mod.rs:268` (12->13 `w_*` slots), `host.rs:185` (5->8 cleared tables), `defs.rs:177`, `defs_world.rs` (`famous_label`).
  5. `tests/full_85_stems_parity.rs` omits an assertion for the 20 untiered dead historical people (`209 + 405 + 1380 + 20 = 2014`) and its doc/name mentions `85` while asserting `88` active files (85 required + 3 excluded).
- **v1 Reference:** N/A (v2 documentation & test hygiene).
- **Target Files:**
  - `v2/crates/sim-data/src/data_val.rs:26`
  - `v2/crates/sim-data/src/registry_ingest.rs:330-404`
  - `v2/crates/sim-data/src/{registry.rs, def_id.rs, defs.rs, defs_items.rs, defs_world.rs, records_entities.rs, records_entities_item_sect.rs, records_world_aux.rs}`
  - `v2/crates/sim-state/src/{import_keys.rs, session_state.rs, world_db/mod.rs}`
  - `v2/crates/sim-session/src/host.rs:185`
  - `v2/crates/sim-data/tests/{full_85_stems_parity.rs, loader_and_assets.rs}`
- **Exact Fix Spec:**
  1. Update `data_val.rs:26` doc comment to accurately state that keys parsed from JSON are canonically sorted alphabetically (via `serde_json::Map` `BTreeMap`) and stored deterministically in `OrdMap` (do **not** edit write-locked `v2/Cargo.toml`).
  2. Narrow `registry_ingest.rs:330-404` helpers to `pub(crate) fn` with concise `///` doc comments.
  3. Update all stale doc-comment counts listed above (re-checking final counts after `RC01-P2-18`), add a unit test for `Interner::key_of`, add an assertion for the 20 untiered dead people in `full_85_stems_parity.rs` (clarifying `85 required / 88 active` in its module doc), and optionally remove `cast_ratings_count`/`history_people_count` (updating `loader_and_assets.rs:48-49` to check `.entries.len()` and `.people.len()`). Keep the 11 future-milestone registries intact unless explicitly cut.

---

## Rejected False Positives

### RC01-FP-01: `sim-api/{command,view}.rs` claimed to exceed 600-LOC cap
- **Rejected Finding:** `[R4_C04 P2-6]` *(foundation `sim-api` slice only; non-foundation desktop/edge/tools files remain in RC_04)*
- **Verification & Rationale:** `v2/tools/v2_check.py:38-39, 534-545` sets the Rust LOC soft cap to **800 LOC** (hard cap **1,200 LOC**, excluding `#[cfg(test)]`). The 600-LOC target applies only to `v2/apps/web/src/`. `v2/crates/sim-api/src/command.rs` (`694` LOC) and `v2/crates/sim-api/src/view.rs` (`707` total / `624` countable LOC) both pass `python -I v2/tools/v2_check.py --only sizes` with `0` warnings.

### RC01-FP-02: `sim-data` LOC headroom near 780-line ceiling
- **Rejected Finding:** `[R4_H02 P3-3]`
- **Verification & Rationale:** All 35 `.rs` files in `v2/crates/sim-data/` are `<= 763` LOC (`full_85_stems_parity.rs` = 763, `records_entities.rs` = 745) and pass both the 780-line audit ceiling and `v2_check.py --only sizes` (800-LOC soft cap) with `0` warnings. Informational headroom note only, not a defect (headroom is already respected in `RC01-P2-18`'s split instruction).

### RC01-FP-03: `TravelerScope::All` absent from v1 `MAP_TRAVELER_FILTERS`
- **Rejected Finding:** `[R4_H01 P3-2]`
- **Verification & Rationale:** `TravelerScope::All` (`v2/crates/sim-api/src/frontend_block.rs:22`) is an intentional v2 extension over v1's 4 filters (`off`, `watched`, `arc_leads`, `elites`), actively tested in `spike_s4.rs:45` and wired across `host_frontend.rs`, `host_views.rs`, `MapLensPopover.tsx`, and `MapBottomBar.tsx`.

### RC01-FP-04: `AuctionId` legacy `"a"` alias shares prefix letter with v1 `event_stories`
- **Rejected Finding:** `[R4_H01 P3-5]`
- **Verification & Rationale:** `v2/crates/sim-core/src/ids.rs:251-256` already documents `/// Identifier for an auction record ("c123", also parses "a123")`, strong Rust typing prevents cross-type confusion, `event_stories` is keyed by `String` (never `AuctionId`), and legacy `"a"` parsing is covered by `ids.rs:297`.

### RC01-FP-05: `MoneyLedger` `1e-9` ULP vs `1e-6` tolerance & `whole_stones as f64` > `2^53`
- **Rejected Finding:** `[R4_H06 P3-7]`
- **Verification & Rationale:** At balances above `~1.6e7`, `ledger/mod.rs:326, 409` still clamps `actual = amount.min(available.max(0.0))` with zero Formula H leak; `NEGATIVE_BALANCE_TOLERANCE = 1e-6` is intentionally wider to absorb cumulative float rounding; `2^53 ≈ 9 × 10^15` whole stones exceeds world money supply (`~2.6 × 10^6`) by 9 orders of magnitude and is unreachable in gameplay.
