MASTER_COUNTS: P0=1 P1=19 P2=36 P3=36 REG=28 PRE=64 DROPPED_DUPES=4
DEFERRED_M1: P0=1 P1=0 P2=1 P3=1 (RC602-P0-01 & RC602-P2-16 [DEFERRED-ORACLE-LOCK]; RC601-P3-10 [DEFERRED-POST-W13])

# M1: Reconciled Master Plan — Foundation, State, Rules & Combat (Wave 13 Lanes `1A`, `1B`, `2A`, `2B`)

- **Owner:** `@sync-found-rules` (Round 6 Cross-Consolidation Swarm, Post-Wave 12, Baseline `HEAD` `7e97463e8`)
- **Sources Reconciled:**
  - `production/qa/swarm-audit-r6/consolidated/RC6_01_foundation.md` (`50` in-lane RCs + `19` `HO601-*` handoffs + `2` FPs + `31` merged raw dupes = `102` raw)
  - `production/qa/swarm-audit-r6/consolidated/RC6_02_rules_combat.md` (`46` in-lane RCs + `34` `XHANDOFF-*` handoffs + `1` FP + `33` merged raw dupes = `114` raw)
- **Exact Conservation Accounting (`96` input in-lane RCs + `53` handoffs + `1` incoming cross-lane dupe):**
  - **Active Wave 13 `M1` Backlog:** **`92` RCs** (`P0=1, P1=19, P2=36, P3=36`; **`28` `[REGRESSION]` / `64` `[PRE-EXISTING]`**):
    - Sub-Lane `1A` (`sim-core`, `sim-api`, `sim-data`, `bridge-types`): **`30` RCs** (`1 P0, 6 P1, 13 P2, 10 P3`; `12 REG / 18 PRE`) + `6` zero-double-count `[CONTRACT-SYNC]` `sim-api` wire additions owned by `M3`/`M4` RCs
    - Sub-Lane `1B` (`sim-state`, `save_sparse*.rs`, `save_world.rs`): **`18` RCs** (`0 P0, 5 P1, 8 P2, 5 P3`; `4 REG / 14 PRE`) + `C-16` 2-line test literal sync (`save_world.rs:303,348`)
    - Sub-Lane `2A` (`sim-rules`): **`28` RCs** (`0 P0, 6 P1, 11 P2, 11 P3`; `12 REG / 16 PRE`)
    - Sub-Lane `2B` (`sim-combat`): **`16` RCs** (`0 P0, 2 P1, 4 P2, 10 P3`; `0 REG / 16 PRE`)
  - **Deferred Out of Wave 13 Active Execution (`3` RCs — all `[PRE-EXISTING]`):**
    - `RC602-P0-01` (`P0`, `2B`, `[DEFERRED-ORACLE-LOCK]`): `raw_expr.rs` / `pack_expr.rs` / `raw_art.rs` 500+ effect-action alias omissions (shared verbatim by v1 C++ `build_compiler.hpp`; breaks `121/379` write-locked `combat_vectors.json` parity tests).
    - `RC602-P2-16` (`P2`, `2B`, `[DEFERRED-ORACLE-LOCK]`): `has_buff_batch_ended_listener` `!fl.has_kind` omission (breaks write-locked `combat_vectors.json` parity tests).
    - `RC601-P3-10` (`P3`, `1A`, `[DEFERRED-POST-W13]`): `sim-data` static gameplay `f32 -> f64` widening (deferred to avoid breaking parallel `sim-world`/`sim-session` Wave 13 lanes).
  - **Dropped / Deduplicated (`DROPPED_DUPES=4`):**
    1. **`RC601-P1-06`** (`P1`, `[REG]`, `ItemCardDto.sealed` / `C-05`): **DROPPED AS RETIRED-FEATURE FP.** Verified in v1 oracle (`event_data_validator.gd:10` `RETIRED_TREASURES := ["dao_an"]`, `game_session.gd:7286-7287`) and live Rust (`actions/turn_cult_treasures.rs:58-65`: `"unseal_item"` always returns retired error `"rule 6, retired"`). `M4 (8B)` deletes dead unseal picker (`RC608-P1-27`); `1A` adds ONLY `ItemCardDto.attuned_way_id: Option<String>` for bound `dao_slip`.
    2. **`RC6_06:XCR-P3-03`** (incoming from `M3`): Absorbed as duplicate of already-owned `RC601-P3-01` (`1A`, `bridge-types` NodeNext `.js` import rewriter).
    3. **`HO601-03 == XHANDOFF-P1-17`**: Deduplicated across `RC6_01`/`RC6_02` (`views/dao.rs:405-406,474-475` `free_remaining: 0`), claimed once by `M3 (5C)`.
    4. **`HO601-06 ⊂ XHANDOFF-P0-02`**: Deduplicated across `RC6_01`/`RC6_02` (`views/fight.rs:156-157` 4-way `SetFightPrep`), claimed once by `M3 (5A/5C)`.
  - **Conservation Check:** `92 (active) + 3 (deferred) + 1 (dropped RC601-P1-06) = 96 == 50 (RC6_01) + 46 (RC6_02)`. All `50` remaining unique cross-crate handoffs (`19 HO601 + 34 XHANDOFF - 2 handoff dupes - 1 external HO601-17`) are verified claimed by `M2`/`M3`/`M4` (`0` orphans, `0` overlaps).

---

## Wave 13 Disjoint File Ownership & Compile-Barrier Sequencing (`M1`)

| Sub-Lane | Strictly Owned Paths (100% Disjoint from All Other Lanes) | Active RCs (`P0/P1/P2/P3`) | `[REG]` / `[PRE]` | Write-Lock Edits |
|---|---|---:|---:|---:|
| **`1A`** | `v2/crates/sim-core/**`, `v2/crates/sim-api/src/**`, `v2/crates/sim-data/{src,tests}/**`, `v2/packages/bridge-types/{package.json,scripts/**,src/**,dist/**}` | **`30`** (`1/6/13/10`) | `12 / 18` | `0` |
| **`1B`** | `v2/crates/sim-state/{src,tests}/**`, `v2/crates/sim-session/src/save_sparse*.rs`, `v2/crates/sim-session/src/save_world.rs` | **`18`** (`0/5/8/5`) | `4 / 14` | `0` |
| **`2A`** | `v2/crates/sim-rules/**` | **`28`** (`0/6/11/11`) | `12 / 16` | `0` |
| **`2B`** | `v2/crates/sim-combat/**` | **`16`** (`0/2/4/10`) | `0 / 16` | `0` |

**Compile & Ordering Rules:**
- **Stage 1 Barrier (`1A` lands first or alongside coordinated consumers):** `1A` adds fields to `sim-api` DTOs (`PendingModalPayload`, `TieRowDto`, `TalismanItemDto`, `TribulationDetailView`, `ItemCardDto`, `SectWarDto`, `SectView`, `AbodeDetailView`, `WorldSummaryView`, `ObserverDashboardView`, `SuccessionDetailView`, `PlaceDetailView`, `QuestSummaryDto`, `DaoDoView`, `DaoWayGraphView`, `MarketPriceDto`, `CharacterFinderRowDto`, `SettingsView`, `SettingsPatch`, `MapProvinceCell`, `MapSnapshotView`, `MapTravelerCluster`), runs `cargo test -p sim-api -p sim-core --lib export_bindings`, runs `scripts/fix_generated_extensions.mjs` (`RC601-P3-01`), and runs `pnpm --dir v2 --filter @ttd/bridge-types build`.
- **Internal `1A` -> `2A` Sync:** `RC601-P1-03` adds `AssetSource::try_exists*` (`1A`) and `2A` switches `sim-rules/src/text/bilingual_overlay.rs:49,56` to `try_exists(...)?`. `RC601-P3-09` migrates `L10nOverlay::entries` (`Value -> DataVal`) jointly across `1A` (`sim-data/src/l10n.rs:44`) and `2A` (`bilingual_overlay.rs`, `prose_overlay.rs`, `tier2.rs`).
- **`2A` -> `M2 (4B)` Breaking Sync (`IC-01`):** `2A` adds `pub speaker_sect_name: &'a str` (`""` default) to `DialogueExtras<'a>` (`bilingual.rs`); `M2 (4B)` updates BOTH struct literals in `sim-story/src/interaction/dialogue_voice.rs:177-194,435-441`.
- **`M3 (5B)` -> `1B` Breaking Sync (`C-16`):** `M3 (5B)` owns `sim-session/src/save.rs` (`SaveMeta.year: i32`); `1B` updates the two `SaveMeta` test literals in `save_world.rs:303,348`.
- **Strict Zero-Lock Guarantee:** Zero edits to `v2/Cargo.toml`, `v2/crates/*/Cargo.toml`, `v2/clippy.toml`, `v2/eslint.config.mjs`, `v2/tools/v2_check*.py`, `v2/tests/sim-oracle-tests/**`, or `assets/data/**`.

---

## Locked `1A` Wire & Cross-Crate `[CONTRACT-SYNC]` Additions (Zero Double-Counting)

All new `sim-api` DTO fields carry `#[serde(default)]`, zero `serde_json::Value`, zero bare `u64`/`i64` (`0 bigint` in TS):

| Contract | `1A` File & Exact Rust Shape | Downstream Producer / Consumer |
|---|---|---|
| **`C-01`** (`RC601-P1-01`) | `sim-data/src/records_entities.rs:366-395`: `PersonRecord.extras` moved back to slot `167` before `gp_access_toggles..signature_forged_item_name` (`168..=176`); drop `skip_serializing_if` on `167..=175`. (`SectRecord.lineage_elements` stays `Vec<String>`.) | `1B` (`save_sparse_people.rs`, `save_world.rs`), `M2 (3B)` |
| **`C-02`** (`RC601-P0-01`) | `sim-api/src/view_lifecycle.rs:301-352`: `PendingModalPayload` appends `WayGlimpse { offers: Vec<DaoWayOfferDto>, #[serde(default)] #[ts(optional = nullable)] way_id: Option<String> }` (`kind:"way_glimpse"`) and `TribulationReward { #[serde(default)] target_realm_index: i32, rewards: Vec<TribulationRewardDto> }` (`kind:"tribulation_reward"`). | `M3 (5C)` `views/lifecycle.rs:677-686`; `M4 (8A/8B)` |
| **`C-03`** (`RC601-P1-04`) | `sim-api/src/view_story.rs:103-118`: `TieRowDto` appends `#[serde(default)] pub debt_strength: f64` (`0.0..=100.0`); `debt_lt` narrowed to LT currency only. | `M3 (5C)` `views/story.rs:624-649`; `M4 (8C)` `TieCard.tsx` |
| **`C-04`** (`RC601-P1-05`) | `sim-api/src/view_craft_abode.rs:237-265`: `TalismanItemDto` appends `slotted: bool`, `slot_index: Option<u32>`, `reserved: bool`, `consigned: bool`, `#[serde(default = "default_one_u32")] pub qty: u32`. `view_lifecycle.rs:185-212`: `TribulationDetailView` appends `#[serde(default)] pub pha_canh_count: u32`. | `M3 (5A/5C)` `craft_abode_workshop.rs`, `refining.rs`, `views/lifecycle.rs`; `M4 (8B)` `TalismanArsenalTab`, `tribulation/route.tsx` |
| **`C-05` (REPLACED)** | **DROPPED `ItemCardDto.sealed`** (`dao_an` retired). **ADD `[CONTRACT-SYNC]`** on `view_character.rs:181-225`: `ItemCardDto` appends `#[serde(default)] #[ts(optional = nullable)] pub attuned_way_id: Option<String>` (bound `dao_slip`). | `M3 (5C)` `character_inventory.rs`; `M4 (8B)` `RC608-P1-27` |
| **`C-06`** (`RC601-P1-07`) | `sim-api/src/view_world.rs:45-56,130-169`: `SectWarDto` appends `is_vassal: bool`, `sect_key: String`; `SectView` appends `player_expelled: bool`. | `M3 (5C)` `views/world.rs`; `M4 (8C)` `SectActionDialogs.tsx` |
| **`C-07`** (`RC601-P2-01`) | `sim-api/src/view_craft_abode.rs:55-84`: `AbodeDetailView.price_mult` gets `#[serde(default = "default_price_mult")]` (`1.0`); appends `is_rented: bool`, `can_leave_abode: bool`. (`RefiningRecipeDto.tier` doc stays 1-based `1..=5`.) | `M3 (5A/5C)` `views/craft_abode.rs`, `actions/abode_beasts.rs`; `M4 (8B)` `AbodeHeaderActions.tsx` |
| **`C-08`** (`RC601-P2-02`) | `sim-api/src/view.rs:238-285`: `WorldSummaryView` appends `playthrough_status: String`, `biome: Option<String>`, `region_name: Option<String>`, `climate_band: Option<String>`, `temp_c: Option<f64>` (NO `at_war` — use `player_at_war`). | `M3 (5C)` `host_dispatch.rs:33`; `M4 (8A)` `GameMenuOverlay`, `TopHudBar`, `use_shell_media` |
| **`C-09`** (`RC601-P2-03`) | `sim-api/src/view_observer_god.rs:175-215`: new `ObserverWatchlistItemDto { id: String, name: String, subtitle: String, star_level: u8 }` exported in `sim-api/src/lib.rs` & `bridge-types/src/index.ts`; `ObserverDashboardView` appends `sandbox_enabled: bool`, `milestones: Vec<String>`, `arcs: Vec<ObserverWatchlistItemDto>`, `memorials: Vec<ObserverWatchlistItemDto>`. | `M3 (5C)` `views/observer_god.rs`; `M4 (8A)` `HudOverlaysMount`, `ObserverJournalOverlay` |
| **`C-10`** (`RC601-P2-04`) | `sim-api/src/view_lifecycle.rs:139-172`: `SuccessionDetailView` appends `#[serde(default)] pub playthrough_mode: String`. | `M3 (5C)` `views/lifecycle.rs`; `M4 (8C)` `succession/route.tsx` |
| **`C-11`** (`RC601-P3-03`) | `sim-api/src/view_craft_abode.rs:456-490` & `view_story.rs:11-35`: new `PlaceResidentSummaryDto { person_id: String, name: String }` exported; `PlaceDetailView` appends `residents: Vec<PlaceResidentSummaryDto>`; `QuestSummaryDto` appends `total_stages: Option<u32>`. | `M3 (5C)` `craft_abode_extra.rs`, `views/story.rs`; `M4 (8C)` `quests/route.tsx`, `QuestCards.tsx` |
| **`C-12`/`C-13`** (`RC601-P2-05`, `P3-02`) | `sim-api/src/settings.rs:48-171` & `command.rs:410-415`: audio bus defaults -> `80/80/80/80/80`; add Retreat Wake prefs (`retreat_wake_on_event: bool` default `true`, `retreat_wake_on_season_cap: bool` default `true`, `retreat_max_seasons: u32` default `20`, clamped `1..=200`); `#[ts(optional = nullable)]` on all 19 `SettingsPatch` `Option`s; `#[ts(optional)]` on `Command::BarterCommit.{player_boot_lt, npc_boot_lt}`. | `M3 (5A/5C)` settings persistence; `M4 (8A/8C)` `shared_session.ts`, `SettingsModal`, `barter/route.tsx` |
| **`C-14`** (`RC601-P1-03`) | `sim-data/src/loader.rs:29-48`: `AssetSource` adds fallible `try_exists`, `try_exists_in_override`, `try_is_override_path -> SimResult<bool>`. | `2A` (`bilingual_overlay.rs:49,56`) |
| **`C-15`** (`RC601-P2-19`) | `sim-state/src/world_db/{mod.rs,setters.rs}`: `WorldDb::places_tile_epoch(&self) -> u64` incremented on place insert/tile change/`rebuild_indices`. | `M3 (5B)` `ticker/mod.rs:582-586` |
| **`C-17..C-21` (`[CONTRACT-SYNC]`)** | `1A` additive wire fields supporting `M3`/`M4` RCs (0 extra RC count in `M1`):<br>• `view_dao.rs:126-162`: `DaoDoView` appends `is_player: bool` (`M4:RC608-P0-02`)<br>• `view_dao.rs:248-270`: `DaoWayGraphView` appends `#[serde(default)] #[ts(optional = nullable)] element: Option<String>` (`M4:7B`)<br>• `view_world.rs:344-357`: `MarketPriceDto` appends `max_buy_qty: u32`, `base_value_lt: f64` (`M4:RC608-P1-34`)<br>• `view_observer_god.rs:12-34`: `CharacterFinderRowDto` appends `is_beast: bool` (`M3:XCR-P3-01`)<br>• `view.rs:325-430`: `MapProvinceCell` appends `#[serde(default)] #[ts(optional = nullable)] region_holder_id: Option<String>`; `MapSnapshotView` appends `sect_labels: BTreeMap<String, String>`, `region_labels: BTreeMap<String, String>`; `MapTravelerCluster` appends `#[serde(default)] #[ts(optional = nullable)] lead_realm_tier: Option<u8>`, `route_tiles: Vec<[i32; 2]>` (`M3:5C` + `M4:7A`). | `M3 (5C)` populates all in Wave 13; `M4 (7A/7B/8B/8C)` consumes directly |

---

## Active Wave 13 P0 Backlog (`1` Item — `1A`)

### `RC601-P0-01` `[Lane 1A: sim-api / bridge-types]` `[PRE-EXISTING]` — `PendingModalPayload` omits `WayGlimpse` and `TribulationReward`, causing invisible-blocker softlocks (`glimpse_waiting` / `tribulation_reward_waiting`)
- **Files:** `v2/crates/sim-api/src/view_lifecycle.rs:301-352`, `v2/crates/sim-api/src/lib.rs`, `v2/packages/bridge-types/{src,dist}/**`
- **Fix Spec (`C-02`):** Import `crate::view_dao::DaoWayOfferDto` into `view_lifecycle.rs`; append `WayGlimpse { offers: Vec<DaoWayOfferDto>, #[serde(default)] #[ts(optional = nullable)] way_id: Option<String> }` (`kind: "way_glimpse"`) and `TribulationReward { #[serde(default)] target_realm_index: i32, rewards: Vec<TribulationRewardDto> }` (`kind: "tribulation_reward"`). Regenerate `ts-rs` bindings, run `.js` rewriter, rebuild `@ttd/bridge-types`.
- **Tight-LOC Note:** `view_lifecycle.rs` `352 -> ~387` LOC (`<= 780`, safe without split).
- **Mandatory Regression Test:** `v2/crates/sim-api/src/view_tests.rs::pending_modal_serializes_way_glimpse_and_tribulation_reward` — serialize/deserialize `PendingModalView` with both `WayGlimpse` (with `way_id: Some("w1")` and `None`) and `TribulationReward { target_realm_index: 2, rewards }`; verify `"kind": "way_glimpse"` / `"tribulation_reward"`, `export_all_bindings()` passes, and generated `PendingModalPayload.ts` contains both union arms with `0 bigint`.

---

## Active Wave 13 P1 Backlog (`19` Items: `6` in `1A`, `5` in `1B`, `6` in `2A`, `2` in `2B`)

### Sub-Lane `1A` P1s (`6`: `5 REG / 1 PRE`)

1. **`RC601-P1-01` `[REG]` (`sim-data/src/records_entities.rs:367-395`) — `PersonRecord` inserts 9 `skip_serializing_if` fields before `extras`, corrupting positional `rmp_serde` and breaking legacy 168-slot tag-2 saves.**
   - *Fix (`C-01`):* Move `pub extras: OrdMap<String, Value>` back to slot `167` immediately after `life_ledger`, followed by `gp_access_toggles..signature_forged_item_name` at `168..=176`. Remove `skip_serializing_if` on `167..=175` (retaining `#[serde(default)]` on `167..=176`).
   - *LOC:* `records_entities.rs` net `0` LOC; new tests go in new `v2/crates/sim-data/tests/records_wire_roundtrip.rs` (do NOT touch `full_85_stems_parity.rs` at `760` LOC).
   - *Test:* `records_wire_roundtrip.rs::person_record_positional_rmp_roundtrip_and_legacy_168_slot_extras` — encode with `None` slots + `Some("ky_go")` + non-empty `extras` via positional `rmp_serde::encode::to_vec` and assert lossless decode; also decode a 168-slot positional array with slot `167` map into `extras`.
2. **`RC601-P1-02` `[REG]` (`sim-data/src/shard.rs:188-226`, line `224`) — Override sharded stem (`manifest_is_override == true`) leaks base shard files via `source.read_bytes`.**
   - *Fix:* Branch on `manifest_is_override`: call `source.read_bytes_in_override(&shard_path)?` when `true`, `source.read_bytes(&shard_path)?` when `false`.
   - *LOC:* `shard.rs` `+4` LOC (safe); test in `loader_and_validation_negatives.rs` (`449` LOC).
   - *Test:* `loader_and_validation_negatives.rs::override_sharded_stem_rejects_missing_override_shard_without_base_fallback` — base `s/_shard_manifest.json` + `s/p0.json`, override `s/_shard_manifest.json` without override `s/p0.json` -> assert `Err(SimError::NotFound)`; also assert single-shard override without override manifest still merges.
3. **`RC601-P1-03` `[REG]` (`sim-data/src/{loader.rs:479-522, l10n.rs:135-156, shard.rs:188-205}`) — `FsAssetSource::exists*` swallows symlink-escape `SimError::Invariant`.**
   - *Fix (`C-14`):* Split `FsAssetSource` into new `v2/crates/sim-data/src/loader_fs.rs` (`~280` LOC, dropping `loader.rs` from `727` to `~460` LOC). Add `try_exists`/`try_exists_in_override`/`try_is_override_path -> SimResult<bool>` on `AssetSource` propagating `SimError::Invariant`; remove `exists()` TOCTOU pre-checks in `l10n.rs` & `shard.rs` (fall back only on `Err(SimError::NotFound)`).
   - *LOC:* **PRE-EDIT SPLIT REQUIRED** (`loader.rs` `727 -> ~460` + `loader_fs.rs` `~280`).
   - *Test:* `loader_and_validation_negatives.rs::fs_source_rejects_escaping_l10n_and_shard_meta_symlinks` — escaping symlinks at `override/l10n/vi/ui_terms.json` and `override/<stem>/_meta.json` both return `Err(SimError::Invariant)`.
4. **`RC601-P1-04` `[PRE]` (`sim-api/src/view_story.rs:103-118`) — `TieRowDto` lacks `debt_strength: f64`, mixing dimensionless favour (`0..=100`) into LT currency `debt_lt`.**
   - *Fix (`C-03`):* Append `#[serde(default)] pub debt_strength: f64` (`0.0..=100.0`), narrow `debt_lt` doc to currency only, regenerate `@ttd/bridge-types`.
   - *LOC:* `view_story.rs` `168 -> ~180` LOC (safe).
   - *Test:* `view_tests.rs::tie_row_dto_defaults_debt_strength_separately_from_debt_lt` — legacy payload omitting `debt_strength` defaults to `0.0`; live `{ debt_strength: 45.0, debt_lt: 0.0 }` roundtrips & exports as `number`.
5. **`RC601-P1-05` `[REG]` (`sim-api/src/view_craft_abode.rs:237-265`, `view_lifecycle.rs:185-212`) — `TalismanItemDto` omits `slotted`/`slot_index`/`reserved`/`consigned`/`qty` (and `TribulationDetailView` omits `pha_canh_count`).**
   - *Fix (`C-04`):* Append `slotted: bool`, `slot_index: Option<u32>`, `reserved: bool`, `consigned: bool`, `qty: u32` (`default = 1`) to `TalismanItemDto`, plus `pha_canh_count: u32` to `TribulationDetailView`; regenerate `@ttd/bridge-types`.
   - *LOC:* `view_craft_abode.rs` `490 -> ~540` LOC (safe).
   - *Test:* `view_tests.rs::talisman_item_dto_defaults_and_exports_slot_fields` — legacy payload omitting new fields defaults `slotted=false, slot_index=None, reserved=false, consigned=false, qty=1`; populated payload roundtrips & exports to `TalismanItemDto.ts`.
6. **`RC601-P1-07` `[REG]` (`sim-api/src/view_world.rs:45-56,130-169`) — `SectWarDto` omits `is_vassal`/`sect_key` and `SectView` omits `player_expelled`.**
   - *Fix (`C-06`):* Append `#[serde(default)] pub is_vassal: bool` and `#[serde(default)] pub sect_key: String` to `SectWarDto`, plus `#[serde(default)] pub player_expelled: bool` to `SectView`; regenerate `@ttd/bridge-types`.
   - *LOC:* `view_world.rs` `434 -> ~454` LOC (safe).
   - *Test:* `view_tests.rs::sect_war_dto_defaults_and_exports_is_vassal` — legacy payload defaults `is_vassal=false, sect_key=""`, `player_expelled=false`; populated payload roundtrips & exports to `SectWarDto.ts`/`SectView.ts`.

### Sub-Lane `1B` P1s (`5`: `2 REG / 3 PRE`)

7. **`RC601-P1-08` `[PRE]` (`sim-session/src/save_world.rs:73-114, 193-220`) — `save_world.rs` skips `f64` finiteness validation on `RegionRecord.{population, pop_units}` (Tag-3 & Tag-2) and all hot-table `f64` fields on Tag-2 decode.**
   - *Fix:* Validate `db.regions.{population, pop_units}` in `check_rest_finiteness`; add `check_hot_tables_finiteness(session, db)` invoked only on Tag-2 branch of `decode_world_ttd2`. Do NOT call `db.ledger.check_finite()` inside `encode_world_ttd2` (preserves `adversarial_fuzz.rs:300-335`).
   - *LOC:* `save_world.rs` `408 -> ~550` LOC (safe).
   - *Test:* `save_world.rs::decode_and_encode_reject_non_finite_region_and_tag2_hot_tables` — reject `RegionRecord { population: Some(NAN) }` and `pop_units: Some(INF)` on encode + Tag-3 decode, and Tag-2 archive with `PersonRecord.age = NAN` / `ProvinceRecord.infra = Some(INF)`.
8. **`RC601-P1-09` `[REG]` (`sim-state/src/ledger/{mod.rs:726-737, escrow.rs:29-46}`, `sim-state/src/import_tables.rs:64-83,465`) — Empty `MarketKey("")` accepted by `check_holder_id`/`hold_fee`/`import_money_table` + missing `hold_fee` overflow check.**
   - *Fix:* Reject `Holder::Pool(k) | Holder::Stash(k) if k.0.is_empty()` in `check_holder_id` (keep `"mk:s1"` accepted for `story_engine_events.rs:599`); reject empty `rest`/`sid` in `import_tables.rs`; pre-check `checked_f64_add(self.escrow_deposited, amt, ...)` before debiting payer in `hold_fee`.
   - *LOC:* Split math helpers into `ledger/checked_math.rs` (`~70` LOC); new tests in new `v2/crates/sim-state/tests/ledger_hardening.rs` (keep `import_and_ledger.rs` at `673` LOC).
   - *Test:* `ledger_hardening.rs::empty_market_key_rejected_and_hold_fee_overflow_is_atomic` — reject `Pool("")`/`Stash("")` in `transfer`/`mint`/`burn`/`hold_fee`, reject `"pool:"`/`"stash:"`/`"mk:"` in `import_godot_json_save`, verify `escrow_deposited = f64::MAX` fails atomically with unchanged payer balance.
9. **`RC601-P1-10` `[PRE]` (`sim-state/src/ledger/{mod.rs:338-462,739, escrow.rs:29-46, batch.rs:44-320}`) — `MoneyLedger` launders `NaN` balances to `0.0` while minting/crediting, omits pre-mutation overflow checks, and saturates whole stones `> 2^53`.**
   - *Fix:* Extract `v2/crates/sim-state/src/ledger/checked_math.rs` (`MAX_EXACT_WHOLE_STONES = 1_i64 << 53`, `checked_f64_add`, `checked_player_whole_stones`). Fail closed with `SimError::Invariant` on `!available.is_finite()` across all 7 debit/batch paths; validate destination + counter/escrow sums BEFORE mutating balances; enforce `<= 2^53` whole-stone ceiling.
   - *LOC:* **PRE-EDIT SPLIT REQUIRED** (`ledger/mod.rs` `745 -> <= 760` via `ledger/checked_math.rs` `~70` LOC).
   - *Test:* `ledger_hardening.rs::nan_source_balance_overflow_and_whole_stone_ceiling_fail_closed` — `NaN` source fails closed without zeroing/crediting across all 7 paths; `f64::MAX` destination leaves sender unchanged; rejects `(1_i64 << 53) + 1` in `hold_fee` and `1e20` on player ops.
10. **`RC601-P1-11` `[REG]` (`sim-state/src/import_tables.rs:144-162`) — `import_people` defaults omitted `"alive"` to `true` for ledger seeding while `PersonRecord` decodes `alive` as `false`.**
    - *Fix:* Insert `"alive": Value::Bool(true)` into `obj` when absent before decoding `PersonRecord` (oracle `money_ledger.gd:567`); reject non-bool `"alive"` with `SimError::SaveCorrupt`.
    - *LOC:* `import_tables.rs` `661 -> ~726` LOC across all `1B` edits (safe).
    - *Test:* `ledger_hardening.rs::import_people_missing_alive_defaults_true_on_both_record_and_ledger` — import NPC omitting `"alive"` with `"linh_thach": 42.5`, assert `rec.alive == true`, `db.living().contains(&pid)`, `db.audit().is_ok()`, and `"alive": null` -> `Err(SaveCorrupt)`.
11. **`RC601-P1-12` `[PRE]` (`sim-state/src/{import_tables.rs:395-425, import_json.rs:460-470, ledger/escrow.rs}`) — `import_auctions` drops v1 player `reserved_listing_fee` escrow, draining market pools (`M`) on settlement/cancellation.**
    - *Fix:* Add `MoneyLedger::seed_escrow_hold(&mut self, lot: FeeLotKey, payer: &Holder, whole_stones: i64) -> SimResult<()>` (credits `escrow_deposited` + inserts `EscrowHold` without double-debiting player). Pass `player_id: Option<PersonId>` into `import_auctions`; seed `Holder::Player` holds and set `lot["escrow_held"] = true` for active `"pending"` lots on `"announced"`/`"open"` auctions with `reserved_listing_fee > 0` and `escrow_held != Some(true)`.
    - *LOC:* Safe (`escrow.rs` +20 LOC, `import_tables.rs` <= 726 LOC).
    - *Test:* `ledger_hardening.rs::import_auctions_seeds_player_reserved_listing_fee_escrow` — import active player consignment without `"escrow_held"`, assert `check_escrow_invariant().is_ok()`, `|gap| < 1e-5`, `escrow_held == true`, and `release_fee` restores `75.0` to `Holder::Player` with zero pool debit.

### Sub-Lane `2A` P1s (`6`: `3 REG / 3 PRE`)

12. **`RC602-P1-01` `[PRE]` (`sim-rules/src/items/sets.rs:123-126`) — `items::sets::active_mod_sources` drops `artifact_attack_pct` from `tb-xich-kim-furnace` set bonus.**
    - *Fix:* Remove `if is_artifact_local(&m.stat) { return false; }` (oracle `stat_sheet.gd:950-1011` filters `_ARTIFACT_LOCAL_SET` only on individual item affixes, never set bonuses).
    - *LOC:* `sets.rs` `-4` LOC (`134` LOC).
    - *Test:* `v2/crates/sim-rules/tests/rules_wave13_tests.rs::set_bonus_retains_artifact_attack_pct` — real `GameData` + `tb-furnace-apron` + `tb-red-gold-furnace-sword` emits `artifact_attack_pct == 6.0` and `khi_huyet_pct == 6.0`, while `items::stats::lines` still excludes artifact-local stats.
13. **`RC602-P1-02` `[PRE]` (`sim-rules/src/text/bilingual.rs:36-85,428`) — `DialogueRenderReq::speaker_sect` conflates internal `sect_key` with player-facing `{sect}` display name.**
    - *Fix (`IC-01`, coordinated with `M2:4B` `dialogue_voice.rs`):* Keep `DialogueRenderReq.speaker_sect` strictly as `sect_key`; add `pub speaker_sect_name: &'a str` (default `""`) to `DialogueExtras<'a>` and substitute `if !extras.speaker_sect_name.trim().is_empty() { extras.speaker_sect_name } else { req.speaker_sect }` at `:428`.
    - *LOC:* `bilingual.rs` `701 -> ~726` LOC across `2A` (if `> 750`, move `pick_regional_rumour` into `bilingual_address.rs` at `333` LOC).
    - *Test:* `rules_wave13_tests.rs::dialogue_sect_key_vs_display_name` — match `sect_key: "tuyet_van_tong"`, pass `speaker_sect_name: "Tuyết Vân Tông"`, assert output contains `"Tuyết Vân Tông"` and NOT `"tuyet_van_tong"`.
14. **`RC602-P1-03` `[REG]` (`sim-rules/src/crafting/{refinery.rs:314-432, refinery_fuel.rs:59}`) — `plan_refine` omits `OP_TEMPER_B` grade cap & emits unchanged grade, omits `OP_REATTUNE_ART` `grade < 3` & `OP_TIER_RAISE` `tier == from_tier + 1`, and `refinery_fuel.rs:59` zeroes `grades_max` on empty `GameData`.**
    - *Fix (`IC-02`):* Default `grades_max` to `4` on empty `grades` (`refinery_fuel.rs:59`); add `pub realm_index: Option<usize>` (`None` default) to `RefineRequest`; enforce `OP_TIER_RAISE`/`OP_COMMISSION` `tier == from_tier + 1` (`"invalid_tier"`), `OP_TEMPER_B` `tier_ceil`/`grade_cap` (`"grade_cap_reached"`) + output `grade = (req.grade + 1) as u32`, `OP_REATTUNE_ART` `grade >= 3` (`"grade_too_low"`), `realm_too_low`, and `unknown_base`.
    - *LOC:* `refinery.rs` `~517` LOC (safe).
    - *Test:* `rules_wave13_tests.rs::plan_refine_temper_b_reattune_and_tier_raise_guards` — all 7 boundary cases (T0G2 cap, T2G2 low-skill cap, T2G1 advances to `grade == 2`, `OP_REATTUNE_ART` G2 refused / G3 ok, `OP_TIER_RAISE` non-adjacent refused, `realm_too_low`, empty `GameData` `grade_cap == 4`).
15. **`RC602-P1-04` `[PRE]` (`sim-rules/src/crafting/talismans.rs:215-298,365-430`) — `plan_draw` & `template_facts` skip `realm_too_low`, `pattern_required` (`suc_dia`), Phù Bảo art validation/element derivation, and reject `-1` tier sentinel.**
    - *Fix (`IC-03`):* Add `realm_index: Option<i64>`, `known_pattern: Option<bool>`, `sealed_element: &'a str` to `TalismanDrawInput` (default `None`/`""`). Allow `tier == -1` on `is_phu_bao` (resolves to `min_realm`); enforce `realm_too_low` & `pattern_required`; validate `is_phu_bao` `template_id` in `gd.combat_arts` and map engine element -> game element.
    - *LOC:* `talismans.rs` `~604` LOC (safe).
    - *Test:* `rules_wave13_tests.rs::plan_draw_realm_pattern_and_phu_bao_art_validation` — `suc_dia` pattern check, scaled `tier: 3` with `realm_index: Some(1)` refused, nonexistent `"fire_talisman"` refused, real fire combat art with `tier: -1` approved at `tier == 2, element == "hoa"`.
16. **`RC602-P1-05` `[REG]` (`sim-rules/src/text/bilingual.rs:246-247,378`) — `render_dialogue_with_meta` applies `en_PSEUDO` after token substitution, mangling dynamic names.**
    - *Fix:* Thread `is_pseudo: bool` into `render_from_table`/`fallback_line` so Formula F3 `pseudo_transform` runs on raw template BEFORE `substitute_tokens` (leaving `RenderedDialogue.text_en` untransformed and dynamic tokens verbatim).
    - *LOC:* `bilingual.rs` `+12` LOC (watched at `~726` LOC).
    - *Test:* `rules_wave13_tests.rs::dialogue_en_pseudo_preserves_dynamic_tokens` — render `"Hello {npc}, greetings from {sect} and {spouse}."` under `en_PSEUDO`, assert `««...»»` delimiters, verbatim `"Han Li"`/`"Azure Cloud"`/`"Nangong Wan"`, and transformed static words.
17. **`RC602-P1-06` `[REG]` (`sim-rules/src/text/prose_overlay.rs:407-485`) — `core_from_bank` drops `"tick_duel_kill"` (`"[tick_duel_kill]"` leak) and key normalizations / sub-bank routing across 9 chronicle families.**
    - *Fix:* **PRE-EDIT SPLIT REQUIRED:** Extract `core_from_bank` + cause inference (`RC602-P2-04`) into new `v2/crates/sim-rules/src/text/prose_core_select.rs`, porting `"tick_duel_kill" => ("cores_coloc_duel", outcome_or("lethal"))` and all 9 families verbatim from `prose_composer.gd:2609-2890`.
    - *LOC:* Drops `prose_overlay.rs` from `706` to `~620` LOC (`<= 780`).
    - *Test:* `rules_wave13_tests.rs::prose_overlay_real_assets_tick_duel_and_nine_families` — load live `assets/data/l10n/{en,vi}/prose_composer.json`, render `"tick_duel_kill"` + all 9 families, assert 0 `"[tick_duel_kill]"` leaks, 0 raw `{tokens}`, and non-default cores in EN & VI.

### Sub-Lane `2B` P1s (`2`: `0 REG / 2 PRE`)

18. **`RC602-P1-07` `[PRE]` (`sim-combat/src/compiler/{pack_action.rs:64, pack_profile.rs:273, raw_art.rs:184, constants.rs:677,690, pack_expr.rs}`) — Packed/state/prep JSON unpackers coerce all JSON boolean modifiers (`true`) to `0.0`.**
    - *Fix (`IC-08`):* Add `pub(super) fn val_as_f64_or_bool(v: &Value) -> f64` in `pack_expr.rs` matching v1 C++ `Adapter::as_double(true) == 1.0`, replacing all 5 sites (+ deduplicating `raw_expr.rs:114-121`). Verified 0 hits in `combat_dll_fuzz_200.jsonl` (0% oracle breakage).
    - *LOC:* Net `-3` LOC in `constants.rs` (`~694`); new tests in new `v2/crates/sim-combat/tests/combat_wave13_tests.rs`.
    - *Test:* `combat_wave13_tests.rs::packed_and_state_bool_modifiers_decode_to_one` — packed `VerbId::Mod`, raw/packed `StateDef.mods`, and `prep_choices` with boolean `true`/`false` decode to `1.0`/`0.0` (`1e-12`).
19. **`RC602-P1-08` `[PRE]` (`sim-combat/src/defence_shields.rs:157,164,205-221`) — `apply_wshields` defers `EventId::ShieldBroken` past mutations and indexes `wshields[wi]` without bounds guard.**
    - *Fix (`IC-09`):* Guard `wi < f.side(dfn_idx).wshields.len()` at loop entry and before `quiet_since`; inside `if !no_wear` when `w.left <= 1e-9`, set `w.left = 0.0`, drop borrow, and fire `EventId::ShieldBroken` immediately before `quiet_since`/`*rest`/`*ward_took`/`t.ward_sh` (matching `defence_path.hpp:374-388`).
    - *LOC:* `defence_shields.rs` `271 -> 277` LOC (safe).
    - *Test:* `combat_wave13_tests.rs::apply_wshields_fires_shield_broken_before_mutations_and_guards_bounds` — standing `wshield` (`size = 0.05`) with `ShieldBroken` listener inspecting pre-update state & shrinking `wshields` asserts exact firing order and zero panic.

---

## Active Wave 13 P2 Backlog (`36` Items: `13` in `1A`, `8` in `1B`, `11` in `2A`, `4` in `2B`)

### Sub-Lane `1A` (`13`: `5 REG / 8 PRE`)
- **`RC601-P2-01` `[REG]`** (`sim-api/src/view_craft_abode.rs:55-84`): `AbodeDetailView` `price_mult` default `1.0` + append `is_rented: bool`, `can_leave_abode: bool` (`C-07`).
- **`RC601-P2-02` `[REG]`** (`sim-api/src/view.rs:238-285`, `view_tests.rs`): `WorldSummaryView` append `playthrough_status`, `biome`, `region_name`, `climate_band`, `temp_c` (`C-08`; NO `at_war`).
- **`RC601-P2-03` `[REG]`** (`sim-api/src/view_observer_god.rs:175-215`, `lib.rs`, `bridge-types/src/index.ts`): Export `ObserverWatchlistItemDto`, append `sandbox_enabled`, `milestones`, `arcs`, `memorials` on `ObserverDashboardView` (`C-09`).
- **`RC601-P2-04` `[REG]`** (`sim-api/src/view_lifecycle.rs:139-172`): `SuccessionDetailView` append `playthrough_mode: String` (`C-10`).
- **`RC601-P2-05` `[PRE]`** (`sim-api/src/settings.rs:48-66,163-171`): Align 5 default audio buses to `80/80/80/80/80` (`C-13`), add Retreat Wake prefs (`true/true/20`, clamped `1..=200`), preserve existing `tooltip_lock` when non-empty invalid patch filters empty.
- **`RC601-P2-06` `[REG]`** (`sim-data/src/load_checks.rs:380-385`): Change omitted `dynamic_ages.era_modifier_cap` default from `0.15` to oracle `0.20`.
- **`RC601-P2-07` `[PRE]`** (`sim-data/src/ingest_dao.rs:142-485`): Return `SimResult` from `parse_dao_mods_pack` (fail closed on malformed/non-finite); validate `start_id`, `edge.{from,to}`, `mod_row`, `facet`, zero `node_count`/`edge_count`, and `dao_do_map.starts` in `seen_ids`.
- **`RC601-P2-08` `[PRE]`** (`sim-data/src/load_checks.rs:149-221`, `ingest_meta.rs:339-366`): Validate `entry.base.is_finite()`, `entry.realm <= 4`, `!entry.sig.is_empty()` across `cast_ratings.entries` (0 `Cargo.toml` changes).
- **`RC601-P2-09` `[PRE]`** (`sim-data/src/load_checks.rs:226-434`): Add v1 `game_data.gd:795-1164` cross-field ordering & duplicate-ID checks (`era_*`, `arc_*`, `ambitions`, `archetypes`, `version in 1..=999`).
- **`RC601-P2-10` `[PRE]`** (`sim-data/src/loader_fs.rs`, `tests/loader_and_validation_negatives.rs`): Reject broken/escaping symlinks via `symlink_metadata` in directory scanners; add Windows symlink/junction test alongside `#[cfg(unix)]`.
- **`RC601-P2-11` `[PRE]`** (`sim-core/src/breakdown.rs:96-186`): Add `Breakdown::sanitized_for_wire(&self) -> Self` coercing non-finite `total`/`value` to `0.0` and `after`/`pct` to `None` while preserving internal NaN oracle semantics.
- **`RC601-P2-12` `[PRE]`** (`sim-core/src/ids.rs:241-245,293`): Remove legacy prefix `"a"` from `AuctionId::from_str` (collides with `event_stories`; 0 prod callers).
- **`RC601-P2-13` `[PRE]`** (`sim-data/src/{records_entities_item_sect.rs, records_world.rs, records_world_aux.rs}`, `tests/records_wire_roundtrip.rs`): Annotate `// WIRE-ORDER FROZEN: keep extras strictly last` on all `RestRef` persisted records + positional `rmp_serde` roundtrip test suite.

### Sub-Lane `1B` (`8`: `1 REG / 7 PRE`)
- **`RC601-P2-14` `[PRE]`** (`sim-state/src/{import_keys.rs:77-254, import_tables.rs:155-166}`): Add `PERSON_EXTRAS_KEYS = &["_pending_auction_refund"]` routed into `rec.extras` without unconsumed-key failure.
- **`RC601-P2-15` `[REG]`** (`sim-state/src/world_db/mod.rs:593-623,678-717`): Enforce `MAX_TABLE_ID` on `hook_dirty_people` in `WorldDb::deserialize`, `mark_hook_dirty`, and `restore_hook_dirty`.
- **`RC601-P2-16` `[PRE]`** (`sim-state/src/world_db/{audit.rs, mod.rs:683-716}`, `sim-session/src/save_sparse.rs:442-445,496-503`): Add `WorldDb::verify_non_table_map_ids()` in `audit.rs` called on both Tag-2 and sparse decode; reject duplicate keys in `save_sparse.rs:442-445`.
- **`RC601-P2-17` `[PRE]`** (`sim-state/src/{import_keys.rs, import_json.rs:363-375, session_state.rs:101}`): Audit `rating_pending`/`rating_current` allowlists; normalize duplicate `"map_lens"` + `"observer_map_lens"` on `root["frontend"]`.
- **`RC601-P2-18` `[PRE]`** (`sim-session/src/save_sparse_io.rs:208-283`): Thread `MAX_MSGPACK_DEPTH = 128` guard through `Writer::put_val`.
- **`RC601-P2-19` `[PRE]`** (`sim-state/src/world_db/{mod.rs, setters.rs}`): Add `places_tile_epoch: u64` + `pub const fn places_tile_epoch(&self) -> u64` incremented on place insert/tile change/`rebuild_indices` (`C-15`).
- **`RC601-P2-20` `[PRE]`** (`sim-session/src/{save_sparse.rs:167-218, save_sparse_io.rs:338-344, save_sparse_people.rs}`): Flatten per-person sparse tech index table, add `Arc::as_ptr` fast cache, borrow `&str` keys in `pool_by_key` (~18.3k allocs cut/save).
- **`RC601-P2-21` `[PRE]`** (`sim-state/src/world_db/indices.rs:108-127,368-371`): Short-circuit `!p.alive` in `detach_person_indices`; binary-search `remove_ordered` by `order_slot(id)`.

### Sub-Lane `2A` (`11`: `7 REG / 4 PRE`)
- **`RC602-P2-01` `[PRE]`** (`sim-rules/src/dao/mastery.rs:563-621,668-682`): Preserve node-ID insertion-order tie-breaking in `classify_cluster_nodes` (fixes live clusters `9508`, `9734`) & align `area_fallback_groups`.
- **`RC602-P2-02` `[REG]`** (`sim-rules/src/dao/way_glimpse.rs:42-76`): `ManualAffinity::from_person` collects `tech_kinds` across all `person.techniques` via `technique_entry_with_gd`, uses `slotted_with_cfg`, and falls back to `gd.items_cong_phap.templates` (`IC-06`).
- **`RC602-P2-03` `[REG]`** (`sim-rules/src/cultivation/{cong_phap.rs, cong_phap_progress.rs}`): Switch `set_slot` to `technique_entry_with_gd`; add `_with_gd` companions (`main_entry`, `speed_factor`, `tech_power`, `season_tick`, `add_mastery`) (`IC-05`).
- **`RC602-P2-04` `[REG]`** (`sim-rules/src/text/{prose_overlay.rs, prose_core_select.rs}`): Port `_infer_cause_key` + `cause_phrases_with_{item,sect,place}` anchoring and `"unknown_companion"` for positive/mourning empty `{target}`.
- **`RC602-P2-05` `[REG]`** (`sim-rules/src/text/{prose.rs, prose_tables.rs, prose_overlay.rs}`): Align `is_violent_beat`, `somber_coda` `is_non_lethal_non_death`, `body_has_leaving`, `sect_succession`/`mentor_betrayal`, `inflection_pool`, and opening/coda pool merging & FNV-1a slot keys with `prose_composer.gd`.
- **`RC602-P2-06` `[PRE]`** (`sim-rules/src/text/chronicle_prose.rs:268-276,343-351`): Run `localize_dynamic_place_name(..., true)` on English `compose_colocation`, `compose_ruin_formed`, `compose_living_era`, `compose_evergreen`.
- **`RC602-P2-07` `[REG]`** (`sim-rules/src/text/bilingual.rs:212-285`): Bind `RenderedDialogue.source_tier` from active locale's winning branch (`en`/`en_PSEUDO`/`zh_CN`), not unconditionally `dl_vi`.
- **`RC602-P2-08` `[PRE]`** (`sim-rules/src/crafting/alchemy.rs:358-374`): Refuse unknown `MainHerb` IDs with `CraftPlan::refused("unknown_herb", ...)`.
- **`RC602-P2-09` `[PRE]`** (`sim-rules/src/crafting/refinery_affixes.rs:85-169`): Export `roll_weighted_affixes_gd` matching `item_factory.gd:655-685` (`IC-04`).
- **`RC602-P2-10` `[REG]`** (`sim-rules/src/text/tier2.rs:353-361`): Guard `merge_dialogue_structural_only` on `zh*` locale in addition to `address_mode == "relational"`.
- **`RC602-P2-11` `[REG]`** (`sim-rules/tests/{rules_crafting_tests.rs, rules_wave13_tests.rs}`): Fix vacuous kiln-fallback test in `rules_crafting_tests.rs:138-193` (do NOT edit `alchemy.rs:323` — verified oracle parity) and add deterministic + real-asset tests in `rules_wave13_tests.rs` (ManualAffinity, `allocate_npc_masteries_scored`, Cap #22/#23, `dormant_formations`, `refinery_fuel`, `items/{stats,slots}`, `beasts`, real-overlay prose/dialogue).

### Sub-Lane `2B` (`4`: `0 REG / 4 PRE`)
- **`RC602-P2-12` `[PRE]`** (`sim-combat/src/{types/state.rs:542-568, engine/init_log.rs:106-107}`): Reset `Side` scalar/array fields in place and `.clear()` collections without calling `Self::default()`.
- **`RC602-P2-13` `[PRE]`** (`sim-combat/src/engine/pulse.rs:473-485,545-586`): Iterate `s.buffs`/`s.debuffs` by index in `pulse_expiries`/`pulse_cleanse_ward` instead of `std::mem::take` (keep `pulse.rs <= 772` LOC or extract `engine/pulse_expiries.rs`).
- **`RC602-P2-14` `[PRE]`** (`sim-combat/src/{engine/mod.rs, effects/{fire,mod_eval}.rs, engine/{act,defeat}.rs, ranking.rs, ranking_walk.rs}`): Share `Arc<Profile>` on `Side::profile` & `LadderData::rungs` (keeping `Fight::init`, `PanelJobIn::profile`, and `rung_profile -> &Profile` 100% source-compatible), reuse worker `Box<Fight>` across probes (`IC-10`).
- **`RC602-P2-15` `[PRE]`** (`sim-combat/src/compiler/{raw_art.rs:424-442, sim_build.rs:598-616}`): Add shared `validate_art_bounds` in `raw_art.rs` (`soul_part <= 0.30 + 1e-9`, `charges >= 1`, `talisman_tier`) and call from `sim_build.rs` (net `<= +2` LOC in `sim_build.rs` at `776` LOC).

---

## Active Wave 13 P3 Backlog (`36` Items: `10` in `1A`, `5` in `1B`, `11` in `2A`, `10` in `2B`)

### Sub-Lane `1A` (`10`: `2 REG / 8 PRE`)
- **`RC601-P3-01` `[PRE]`** (`bridge-types/{package.json, scripts/fix_generated_extensions.mjs, dist/generated/*.d.ts}`): Deterministic `.js` extension rewriter for NodeNext compatibility *(absorbs `RC6_06:XCR-P3-03`)*.
- **`RC601-P3-02` `[PRE]`** (`sim-api/src/{settings.rs:76-112, command.rs:410-415}`): `#[ts(optional = nullable)]` on all 19 `SettingsPatch` `Option`s; `#[ts(optional)]` on `Command::BarterCommit.{player_boot_lt, npc_boot_lt}` (`C-12`).
- **`RC601-P3-03` `[REG]`** (`sim-api/src/{view_craft_abode.rs:456-490, view_story.rs:11-35}`): Export `PlaceResidentSummaryDto` + `PlaceDetailView.residents` & `QuestSummaryDto.total_stages` (`C-11`).
- **`RC601-P3-04` `[PRE]`** (`sim-core/src/ord_map.rs:9-11`, `sim-api/src/frontend_block.rs:22,85`): Add `OrdMap::eq_ordered`; update `AutoPauseConfig.preset` & `TravelerScope::All` docs.
- **`RC601-P3-05` `[PRE]`** (`sim-core/src/table.rs:216-229`): Trim trailing `EMPTY_SLOT` & `shrink_to_fit` `Table::slot_of` in `Table::compact()`.
- **`RC601-P3-06` `[PRE]`** (`bridge-types/src/client.ts:17-20`): Add `readonly domainCode?: string` to `SimError`; document `SetFrontendBlock` deprecation.
- **`RC601-P3-07` `[PRE]`** (`sim-data/src/registry_ingest.rs:341`): Fail closed with `SimError::Invariant` on `data.vfx_recipes.alias` bare-ID collision.
- **`RC601-P3-08` `[REG]`** (`sim-data/src/{defs_social,defs_story,ingest_dao,ingest_story,ingest_social,l10n}.rs`): Fix 6 stale doc comments.
- **`RC601-P3-09` `[PRE]`** (`sim-data/src/l10n.rs:44` + coordinated `2A` `sim-rules/src/text/{bilingual_overlay,prose_overlay,tier2}.rs`): Migrate `L10nOverlay::entries` from `OrdMap<String, Value>` to `OrdMap<String, DataVal>`.
- **`RC601-P3-11` `[PRE]`** (`sim-data/src/{ingest_util,registry_ingest,loader,loader_fs}.rs`): Deduplicate `parse_tile_pair`, align `opt_u32`/`req_u32` float policy, bound `FsAssetSource` reads via `Read::take(MAX_ASSET_FILE_BYTES + 1)`, reject trailing `.`/space & Windows reserved names in `validate_logical_path`.

### Sub-Lane `1B` (`5`: `1 REG / 4 PRE`)
- **`RC601-P3-12` `[REG]`** (`sim-state/src/{hydrate_godot/mod.rs:299-303, import_tables.rs}`): Merge expanded `item["def"]` onto `item` (or allowlist `"def"` into `ItemRecord.extras`) + end-to-end `import_godot_json_save` test.
- **`RC601-P3-13` `[PRE]`** (`sim-session/src/save_sparse_session.rs:296-298`): Reject truncated 38-element `SessionLightOwned` arrays (strictly 37 or 39).
- **`RC601-P3-14` `[PRE]`** (`sim-state/src/world_db/setters.rs:106-113`): Validate `old`/`to <= MAX_TABLE_ID` BEFORE clearing `people[*].is_player` in `try_switch_player`.
- **`RC601-P3-15` `[PRE]`** (`sim-state/src/ledger/mod.rs:564-571`): Enforce `season_start_m >= -NEGATIVE_BALANCE_TOLERANCE` in `MoneyLedger::check_finite()`.
- **`RC601-P3-16` `[PRE]`** (`sim-session/src/{save_sparse_io_reader.rs, save_sparse_world.rs}`): Reject duplicate map keys with `Err(corrupt("duplicate map key"))` in sparse binary map readers.

### Sub-Lane `2A` (`11`: `2 REG / 9 PRE`)
- **`RC602-P3-01` `[REG]`** (`cultivation/attempt.rs:399-414`): Use unclamped `resisted_tam_ma` for `unmit_gained` (fixes `protector_tam_ma_saved` near `tam_ma_max`).
- **`RC602-P3-02` `[REG]`** (`text/bilingual_address.rs:101-139`): Add `speaker_female: bool` to `row_defaults_for_lang`.
- **`RC602-P3-03` `[PRE]`** (`cultivation/rules.rs:249,265`): Return `0.0` on non-empty talisman table lacking breakthrough talisman; return `1.0` when `next_er.is_none()`.
- **`RC602-P3-04` `[PRE]`** (`character/traits.rs:133-143,375-384`): Align legacy `person.traits` append & `KIND_LABELS` (keep existing `boon`/`cost` parsing at `:211-216`).
- **`RC602-P3-05` `[PRE]`** (`crafting/alchemy.rs:387`): Remove `tier` clamp to `4` (allow `1..=6` matching `tier_from_price`).
- **`RC602-P3-06` `[PRE]`** (`crafting/formations.rs:151-154`): Clamp `(lv - cap_lv.max(0)).clamp(0, lv)` in `upkeep_with_gp`.
- **`RC602-P3-07` `[PRE]`** (`crafting/herbs.rs:95-115,260-272`): Return `false` in `is_seed_allowed_at_realm` when `seed_rarity_by_realm` is empty; document `gp_age_mult` on `years_until`.
- **`RC602-P3-08` `[PRE]`** (`items/slots.rs:45-50`): Iterate `gd.items_artifacts.base_slots_order` in `EquipConfig::from_game_data`.
- **`RC602-P3-09` `[PRE]`** (`interaction_rules/mod.rs:53-55`): Deprecate legacy `band_rank` in favor of `try_band_rank`.
- **`RC602-P3-10` `[PRE]`** (`text/bilingual.rs:673-687`): Guard `!r.id.is_empty()` in `pick_regional_rumour`.
- **`RC602-P3-11` `[PRE]`** (`text/tier2.rs:91-95,132-136,162-166`): Normalize locale tag aliases (`en-US`, `vi-VN`, `zh`) to canonical overlay keys (`en`, `vi`, `zh_CN`).

### Sub-Lane `2B` (`10`: `0 REG / 10 PRE`)
- **`RC602-P3-12` `[PRE]`** (`engine/statuses_cleanse.rs:125-136`): Deduct `s.qi -= cost; s.spent += cost;` BEFORE evaluating `CastWardDur` (`fight_engine.hpp:4903-4905`).
- **`RC602-P3-13` `[PRE]`** (`engine/statuses.rs:144`): Truncate toward zero (`as i64 as f64`) for `StackGrant` (`fight_engine.hpp:4453`).
- **`RC602-P3-14` `[PRE]`** (`compiler/library.rs:306`): Read `node_cost_min_pct` from `gd.crafting_diagrams.config` (default `-50.0`).
- **`RC602-P3-15` `[PRE]`** (`types/profile.rs:51-77,180`, `ranking_walk.rs:19`): Wrap unused 168-byte `NatalPatchState` as `Option<Box<NatalPatchState>>`.
- **`RC602-P3-16` `[PRE]`** (`compiler/library_load.rs:43-46`): Do not overwrite omitted `cooldown`/`cost_share` fallbacks (`3.0`/`0.05`) with `0.0`.
- **`RC602-P3-17` `[PRE]`** (`compiler/raw_expr.rs:623-628`): Align `RemoveArt::refund_qi_share` (`0.30`) and `CopyFoeArt::dmg_mult` (`0.7`) defaults with `pack_action.rs:520-523`.
- **`RC602-P3-18` `[PRE]`** (`tribulation_settle.rs:126-132`): Return `-1` for `phu_bao_charges_left` when `pb_used == 0` (`IC-11`).
- **`RC602-P3-19` `[PRE]`** (`tribulation.rs:421-438`): Apply `sanctuary_m_eff_floor` on fallback sanctuary scale.
- **`RC602-P3-20` `[PRE]`** (`tribulation.rs:483-496`): Key `slotted_fired` by `(art_id, free_slot, slot)` or document exact `tribulation_runner.gd:832-842` parity.
- **`RC602-P3-21` `[PRE]`** (`compiler/constants.rs`, `engine/{init_log,pulse,clock_moves,talismans_pb}.rs`): Remove avoidable cold/warm `.clone()` calls.

---

## Deferred `M1` Root Causes (`3` Items — Excluded from Wave 13 Active Execution)

| ID | Lane | Sev & Tag | Status | Exact Reason & Required Unlock Gate |
|---|---|---|---|---|
| **`RC602-P0-01`** | `2B` (`sim-combat`) | `P0` `[PRE]` | `[DEFERRED-ORACLE-LOCK]` | v1 C++ `build_compiler.hpp:860-965,1725-1730` shares the exact same key omissions (`target`/`to`, `c_trig`/`coef`, `share_max`/`pct_max`/`pct`/`hp_share`, `heal_share`/`hp_pct`, `count`, `for`, counter `dur`/`decay`, `"for": "art"`). `combat_vectors_oracle.rs::trigger_action_pairs_379_of_379` enforces `TOL = 1e-9` on **121 pairs** against write-locked `v2/tests/sim-oracle-tests/fixtures/combat_vectors.json` (SHA-256 pinned in `oracle_manifest.json`). Preserving strict v1 C++ parity keeps Wave 13 `379/379` green with 0 lock edits. **Unlock Gate:** User-authorized `ALLOW_LOCK_EDIT=1` post-parity combat data/compiler wave signing `oracle_deviations.json` and regenerating `combat_vectors.json` (or normalizing `assets/data/combat_effects.json` + bumping `oracle_manifest.json`). |
| **`RC602-P2-16`** | `2B` (`sim-combat`) | `P2` `[PRE]` | `[DEFERRED-ORACLE-LOCK]` | `has_buff_batch_ended_listener` (`!fl.has_kind` omission on 12 `batch_ended` records) shares the same v1 C++ parity lock (`combat_vectors.json`); bundle into the same post-parity combat wave as `RC602-P0-01`. |
| **`RC601-P3-10`** | `1A` (`sim-data`) | `P3` `[PRE]` | `[DEFERRED-POST-W13]` | Widening static gameplay `f32` fields (`cooldown`, `cost_share`, `weight`, `livability`, `density`) to `f64` touches callers across `sim-world`/`sim-session`; deferred post-Wave 13 to keep Wave 13 parallel lanes compile-clean. |

---

## Tight-LOC Split Watchlist (`<= 780` Rust / `<= 600` Non-Gen TS Hard Ceiling)

| File | Lane | Current LOC | Headroom | Mandatory Action |
|---|---|---:|---:|---|
| `sim-combat/src/compiler/sim_build.rs` | `2B` | **776** | 4 | **CRITICAL:** Put shared `validate_art_bounds` in `raw_art.rs` (`572` LOC); net delta in `sim_build.rs <= +2` LOC. |
| `sim-combat/src/engine/pulse.rs` | `2B` | **762** | 18 | **HIGH:** Keep index-based loop `<= +10` LOC (`<= 772`), else extract `engine/pulse_expiries.rs`. |
| `sim-data/tests/full_85_stems_parity.rs` | `1A` | **760** | 20 | **DO NOT APPEND.** Put new `1A` tests in `loader_and_validation_negatives.rs` (`449`) & new `tests/records_wire_roundtrip.rs`. |
| `sim-state/src/world_db/mod.rs` | `1B` | **747** | 33 | **SPLIT FIRST:** Put `verify_non_table_map_ids` in `world_db/audit.rs` (`265`) & `places_tile_epoch` hook in `world_db/setters.rs` (`438`). |
| `sim-state/src/ledger/mod.rs` | `1B` | **745** | 35 | **SPLIT FIRST:** Extract `checked_math.rs` (`~70` LOC) so `ledger/mod.rs` stays `<= 760`. |
| `sim-data/src/loader.rs` | `1A` | **727** | 53 | **SPLIT FIRST:** Extract `FsAssetSource` into `loader_fs.rs` (`~280` LOC), dropping `loader.rs` to `~460`. |
| `sim-rules/src/text/prose_overlay.rs` | `2A` | **706** | 74 | **SPLIT FIRST:** Extract `core_from_bank` + cause inference into `prose_core_select.rs` (`prose_overlay.rs -> ~620`). |
| `sim-rules/src/text/bilingual.rs` | `2A` | **701** | 79 | Watch (`~726` LOC). If `> 750`, move `pick_regional_rumour` into `bilingual_address.rs` (`333`). |
| `sim-rules/tests/rules_crafting_tests.rs` | `2A` | **689** | 91 | Fix vacuous test in place (`+10` LOC); put all new Wave 13 `2A` tests in new `tests/rules_wave13_tests.rs`. |
| `sim-state/tests/import_and_ledger.rs` | `1B` | **673** | 107 | Put all new `1B` ledger/import tests in new `tests/ledger_hardening.rs`. |
| `sim-combat/tests/combat_mechanics_ranking_oracle.rs` | `2B` | **674** | 106 | Put all new `2B` tests in new `tests/combat_wave13_tests.rs`. |

---

## Cross-Crate Handoff Disposition Ledger (100% Claimed — 0 Orphans, 0 Overlaps)

| Target Master | Claimed Handoffs from `RC6_01` & `RC6_02` |
|---|---|
| **`M2` (`@sync-world-story`)** | `XHANDOFF-P0-01` (`3B:RC6-03-P0-06`), `XHANDOFF-P1-05` (`3B:RC6-03-P1-39`), `XHANDOFF-P1-18` (`3A:RC6-03-P1-14`), `XHANDOFF-P1-20` `s2_people` half (`3B:RC6-03-P1-32/33`), `XHANDOFF-P2-02` (`3B:RC6-03-P2-35`), `HO601-04` `sim-story` half (`4B:RC6-04-P0-09`), `HO601-16` `data_cache` half (`4A:RC6-04-P2-16`), `HO601-19` `duels` half (`3B:RC6-03-P1-34`), plus `IC-01` (`dialogue_voice.rs` sync). |
| **`M3` (`@sync-session-edge`)** | `HO601-01`, `HO601-02`, `HO601-03` *(deduped == `XHANDOFF-P1-17`)*, `HO601-04` (`sim-session` half), `HO601-05`, `HO601-06` *(deduped ⊂ `XHANDOFF-P0-02`)*, `HO601-09`, `HO601-10`, `HO601-11`, `HO601-14`, `HO601-15`, `HO601-16` (`god_mode/ops_world.rs` half), `HO601-18` (`SaveMeta.year` + `save-slots.ts`), `HO601-19` (`actions/observer.rs`), `XHANDOFF-P0-02..05`, `XHANDOFF-P1-01..04`, `XHANDOFF-P1-06..16`, `XHANDOFF-P1-19`, `XHANDOFF-P1-20` (`ticker/mod.rs` half), `XHANDOFF-P2-01`, `XHANDOFF-P2-03..06`, `XHANDOFF-P3-01..03`. |
| **`M4` (`@sync-render-ui`)** | `HO601-07` (`InsectsTab`/null narrowing), `HO601-08` (`text_norm.ts:250`), `HO601-12` (`MapContextMenu.tsx:197-203` -> `7A:RC607-P1-06`), `HO601-13` (`BARTER_BOOT_WIRE_SUPPORTED = true`), dead `dao_an` unseal UI removal (`8B:RC608-P1-27`), stale `sealing_job`/`cong_phap_manuals`/`at_war` cast deletion. |
| **External / Oracle-Lock** | `HO601-17` (`132/236` `assets/data/**/*.json` CRLF->LF breaks pinned `assets_data_sha256` -> tracked in `WAVE13_MASTER_PLAN.md` `[DEFERRED-ORACLE-LOCK]` alongside `RC602-P0-01`/`P2-16`). |
