# Mega-Domain 1 Consolidated Audit & Wave 15 Remediation Blueprint (`1A`, `1B`, `2A`, `2B`)

- **Consolidator:** `@r8c-m1-found-rules` (`sim-core`, `sim-api`, `@ttd/bridge-types`, `sim-data`, `sim-state`, `sim-session/src/{save_sparse*.rs,save_world.rs}`, `sim-rules`, `sim-combat`)
- **Date:** `2026-12-25` | **Regression Baseline:** Git `HEAD 7e97463e8` vs live Post-Wave-14 working tree + v1 oracle (`C:/Users/xphuo/IdeaProjects/my-game-oracle`)
- **Input Reports Interrogated (13 assigned + 2 accepted cross-cutting transfers):**
  - Primary 12: `R8_N01.md` (`0`), `R8_H01.md` (`2`), `R8_N02.md` (`10`), `R8_H02.md` (`8`), `R8_N03.md` (`6`), `R8_H03.md` (`14`), `R8_N04.md` (`14`), `R8_H04.md` (`11`), `R8_N05.md` (`10`), `R8_H05.md` (`13`), `R8_N06.md` (`9`), `R8_H06.md` (`14`) -> **`111`** raw findings.
  - Cross-cutting: `R8_C02.md` (`33` evaluated & routed 33/33 to M3 `5A/5B/5C` per `#293`/`#297`, with M1 providing producer contracts `IC-W15-M1-C02A`, `IC-W15-M1-C02B`, `IC-W15-M1-C02C`); `R8_C03-P3-3` (`1` accepted into M1 `1B` per `#295`/`#296`); `R8_C04-14` (`1` accepted into M1 `1A` per `#297`/`#299`).
  - v1 Test Migration Blueprint folded in: `R8_T01_v1_test_gap.md` clusters **`M01–M03`** (`1A`), **`M21`** (`1B`), **`M04–M07`** (`2A`), and **`M08–M09`** (`2B`) — `10` new test files covering `71` historical v1 suites (all `<= 780` LOC, zero overlap).
- **Exclusions Honored:** `combat_vectors.json` `379/379` oracle-locked semantics, `assets/data/*.json` CRLF, `assets/l10n/ui/zh_CN.po`, `elem_{hu_khong,huyet}_cb.png`, retired `ItemCardDto.sealed`, static `f32 -> f64` widening.

---

## 1. Executive Totals & Exact Conservation Ledger

> **Conservation Identity:** `RAW_IN (146) == VERIFIED_RCS (57) + DUPS_MERGED (51) + REJECTED_FPS (5) + ROUTED_TO_PARTNER (33)` (`0` dropped, `0` duplicated).

| Sub-Lane | Stage | Primary Raw | Cross-Cutting In | Ledger In | Verified RCs | Dups Merged | Rejected FPs | Routed Out | P0 | P1 | P2 | P3 | `[REG]` | `[PRE]` | v1 Test Clusters |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| **`1A`** (`sim-core`, `sim-api`, `sim-data`, `@ttd/bridge-types`) | **S0** | 20 | 1 (`C04-14`) | 21 | **15** | 6 | 0 | 0 | 0 | **2** | **6** | **7** | 7 | 8 | `M01–M03` (3 files) |
| **`1B`** (`sim-state` + `save_sparse*.rs`, `save_world.rs`) | **S0** | 23 | 1 (`C03-P3-3`) | 24 | **12** | 10 | 2 | 0 | 0 | **4** | **5** | **3** | 7 | 5 | `M21` (1 file) |
| **`2A`** (`sim-rules`) | **S1a** | 45 | 0 | 45 | **20** | 24 | 1 | 0 | 0 | **3** | **8** | **9** | 15 | 5 | `M04–M07` (4 files) |
| **`2B`** (`sim-combat`) | **S1a** | 23 | 0 | 23 | **10** | 11 | 2 | 0 | 0 | **5** | **4** | **1** | 1 | 9 | `M08–M09` (2 files) |
| **`R8_C02` Split** (to M3 `5A/5B/5C`) | — | 0 | 33 (`C02`) | 33 | 0 | 0 | 0 | 33 | 0 | 0 | 0 | 0 | 0 | 0 | *(M1 produces `C02A/B/C`)* |
| **M1 TOTAL** | **S0–S1a** | **111** | **35** | **146** | **57** | **51** | **5** | **33** | **0** | **14** | **23** | **20** | **30** | **27** | **10 files (71 v1 suites)** |

---

## 2. Locked Cross-Lane Contracts Involving M1 (`IC-W15-*`)

All contracts below were negotiated and ACKed live on the Swarm board (`#292`–`#299`):

| Contract ID | Producer | Consumer(s) | Status | Exact Locked Specification |
|---|---|---|---|---|
| **`IC-W15-M1-01`** | `1A` (`sim-data/src/l10n.rs`) | `2A` (`bilingual_overlay.rs`, `tier2.rs`) | **LOCKED** | Export `pub const CANONICAL_PERSONALITY_ORDER: &[&str; 37]` and `pub fn canonicalize_tone_by_trait_map` from `sim-data::l10n`, applied inside `fetch_overlay` for `"npc_dialogue_lines"`. Delete duplicate 37-element array in `2A` `bilingual_overlay.rs` and reuse in `bilingual.rs` + `tier2.rs`. |
| **`IC-W15-M1-02`** | `2A` (`cong_phap.rs`, `stat_sheet_phases.rs`) | `5A` (`turn_cult_manuals.rs:421`), `5C` (`fight_compile_sheet.rs:646`) | **LOCKED** (`#296`/`#297`) | `2A` makes `technique_entry` fail closed (`None`) on `def: None` (`RC2A-P2-01`) and restores `gmath::floori` on `extra_art_slots` (`RC2A-P3-04`); `5A` switches `turn_cult_manuals.rs:421` to `technique_entry_with_gd` when `gd` is present; `5C` switches `fight_compile_sheet.rs:646` to `gmath::floori`. |
| **`IC-W15-M1-C02A`** | `1A` (`sim-api/src/command.rs`) | `5A` (`turn_cult_bt.rs`), `8B` (`TribulationPrepControls.tsx`) | **LOCKED** (`#293`/`#294`/`#297`) | Add `#[serde(default)] #[ts(optional = nullable)] burn_life: Option<bool>` to `Command::AttemptBreakthrough` (`R8_C02-P1-05` Cap #23 opt-in) + regen `@ttd/bridge-types`. |
| **`IC-W15-M1-C02B`** | `2A` (`sim-rules/src/character/linh_can.rs`) | `5A` (`turn_cult_bt.rs`) | **LOCKED** (`#293`/`#297`) | Add oracle-exact `LinhCan::awakening_pass(&mut self, gd: &GameData, rng: &mut GodotPcg32) -> Vec<String>` (matching `linh_can.gd:336-346`: `requirement_met`, `variant_chance`, `derived_purity`, `recompute_derived`) + `to_json(&self) -> serde_json::Value` (`R8_C02-P1-06` Cap #24). |
| **`IC-W15-M1-C02C`** | `1A` (`sim-api/src/command.rs`) | `5A` (`actions/refining.rs`) | **LOCKED** (`#297`/`#299`) | Add `#[serde(default)] #[ts(optional = nullable)] variant_elem: Option<String>` on `Command::RefiningOp` (`R8_C02-P3-07`) + regen `@ttd/bridge-types`. |
| **`IC-W15-M1-SETTINGS`** | `1A` (`sim-api/src/settings.rs`) | `6` (`settings-store.ts`), `8A` (`settings_helpers.ts`, `SettingsModal.tsx`) | **LOCKED** (`#297`/`#299`) | Add 7 ADR-0007-pure `#[serde(default)]` presentation fields (`letter_hotkeys: bool = true`, `vsync: bool = true`, `fight_speed: f64 = 1.0`, `fight_auto_pace: bool = true`, `spirit_stone_format: String = "plain"`, `new_player_hints: bool = true`, `quiet_season_mode: String = "toast"`) to `SettingsView` & `SettingsPatch` with `apply_patch` validation matching `ui_windows.json:23-40` + regen `@ttd/bridge-types` (`RC1A-P3-07` / `R8_C04-14`). |
| **`IC-W15-M2-01`** | `2A` (`sim-rules/src/items/slots.rs:120-121`) | `4A` (`natal_sync.rs`, `resolver_checks.rs`), all callers | **LOCKED** (`#295`/`#296`) | `EquipConfig::from_game_data(gd)` defaults `cap2_slots` and `cap3_slots` to `1.0` (matching `EquipConfig::default()`) when `gd.dao_do_capabilities` is empty. |
| **`IC-W15-M2-02`** | `1B` (`session_state.rs`, `import_keys.rs`, `save_sparse_world.rs`) | `3B` (`rating_bg_compile/persist.rs`) | **LOCKED** (`#295`/`#296`) | Add `#[serde(default)] pub max_fights: i64` on `RatingPanelRecord`, add `"max_fights"` to `RATING_PANEL_KEYS`, encode in Tag-3 via bit `0x08` of `rm` (`rm & !0x0F`, zero wire bump, backward-compat `0` default when bit 3 is 0). |
| **`IC-W15-M3-02`** | `1B` (`save_world.rs`, `adversarial_fuzz.rs`), `5B` (`save.rs`) | `5A`/`5B`/`6` | **LOCKED** (`#297`/`#299`) | Preserve `Sha256(compressed)` TTD2 v1 wire format. `5B` (`save.rs`) checks `meta.schema_version == 1` & `meta.year` in `decode_ttd2`; `1B` (`save_world.rs`) validates `meta.season == owned.season`, `parse_godot_u64(&meta.seed) == Some(seed)`, `(meta.year == 0 || meta.year == owned.year)` + `1B` exclusively owns `v2/crates/sim-session/tests/adversarial_fuzz.rs`. |
| **`IC-W15-M3-03`** | `1B` (`session_state.rs`, `save_sparse_session.rs`, `import_keys.rs`) | `5A`/`5B` (`host.rs`, `host_io.rs`, `host_hash.rs`) | **LOCKED** (`#297`/`#299`) | Option B: `1B` appends `#[serde(default)] pub active_diagram_preset: String` and `#[serde(default)] pub next_fight_seq: u32` on `SessionState`, `SessionLightRef`/`SessionLightOwned` (indices `39..=40`, preserving legacy 37- and 39-element `.ttd2` decode), and `ENVELOPE_KEYS`; `5A`/`5B` sync `host.active_diagram_preset` (default `"default"`) and `host.next_fight_seq` (default `1`) on save/load. |
| **`IC-W15-M4-01..06`** | `1A` (`sim-api/src/view_{character,craft_abode,world,story}.rs`, `lib.rs`, `@ttd/bridge-types`) | `5C`, `5A`, `8B`, `8C` | **LOCKED** (`#294`/`#296`/`#297`) | All additive `#[serde(default)]` DTO fields (`#[ts(optional = nullable)]` on `Option` fields): `ItemCardDto.{charges,max_charges,appraised_lt,lost,planted,is_bt,tier}`; `SealableArtDto { id, name }` + `RefiningDetailView.sealable_arts` + `TalismanDetailView.sealable_arts` + `RefiningItemDto.affix_count`; `MarketShowcaseLotDto.{place_id,place_name}`; `AuctionDetailView.{claim_box_here_count,claim_box_place_ids}`; `SectView.{player_contribution,player_standing}`; `SectWarDto.{compact_breach,sect_kind}`; `GreatProjectSummaryDto.{place_id,owner_player_id,founder_sect_id}`; `TieRowDto.{target_sect_id,has_conflicting_pin}`. Export `SealableArtDto` in `lib.rs` & `bridge-types/src/index.ts`. |

---

## 3. Sub-Lane `1A` — Verified Root Causes (`15` RCs: `2` P1, `6` P2, `7` P3) + `M01–M03`

### P1 Findings (`1A`)

#### `RC1A-P1-01` `[REGRESSION]` — `MemoryAssetSource` ASCII case-sensitivity split causes silent override bypass, `NotFound` after `Ok(Some)`, and missed same-layer case collisions
- **Merged Raw IDs:** `R8_N02-P1-01`, `R8_H02-P2-01`
- **Locations:** `v2/crates/sim-data/src/loader.rs:203-209, 240-262, 270-375`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14 added `MemoryAssetSource::resolve_stem_kind` using `eq_ignore_ascii_case` to emulate NTFS dual-existence detection, while leaving `lookup`, `try_is_override_path`, `read_bytes_in_override`, `list_json_files`, and `discover_layers` exact-case and omitting same-layer case-collision detection (`"demo.json"` + `"Demo.json"`).
  2. **Sibling sweep:** Checked all `AssetSource` methods in `loader.rs` (`lookup`, `try_is_override_path`, `read_bytes_in_override`, `list_json_files`, `discover_layers`, `resolve_stem_kind`) plus `loader_fs.rs` / `shard.rs` / `l10n.rs` (NTFS `.JSON` suffix siblings tracked in `RC1A-P2-02`).
  3. **Structural fix design:** Add `find_unique_ci<'a>(map: &'a OrdMap<String, Vec<u8>>, key: &str) -> SimResult<Option<&'a [u8]>>` rejecting >1 ASCII-case-equal entries in the same map with `SimError::Invariant`; route `lookup`, `try_is_override_path`, `read_bytes_in_override`, new `read_bytes_in_base` (`RC1A-P2-04`), and `resolve_stem_kind` through it; switch `discover_layers` and `list_json_files` to case-insensitive `.json` and `/_shard_manifest.json` suffix matching.
- **Writable files:** `v2/crates/sim-data/src/loader.rs`
- **Mandatory P1 regression test (`v2/crates/sim-data/tests/wave15_1a_data_contracts.rs`):** Assert (a) base `"demo.json"` + override `"Demo.json"` returns override payload (never base), (b) base sharded + override `"Demo.json"` returns monolith bytes (never `NotFound`), (c) same-layer `"demo.json"` + `"Demo.json"` fails closed in both `resolve_stem_kind` and `read_bytes`, and (d) `"demo.JSON"` + `"demo/_shard_manifest.json"` rejected by both `discover_active_stems` and `resolve_stem_kind`.

#### `RC1A-P1-02` `[PRE-EXISTING]` — 47 of 85 `REQUIRED_STEMS` (`38` gameplay/rules + `9` presentation) use infallible `parse_*` ingestion and silently accept empty `{"schema_version": 1}` stubs or wrong-typed primary containers
- **Merged Raw IDs:** `R8_N02-P1-02`
- **Locations:** `v2/crates/sim-data/src/registry.rs:451-539`, `v2/crates/sim-data/src/load_checks.rs`, and infallible `parse_*` functions across `ingest_{combat,dao,domain,items,meta,social,story,world}.rs`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Original port wrote `parse_*(&Value) -> T` using `.unwrap_or_default()` / `opt_*` for config stems; Wave 14 converted 17 stems to fail-closed `SimResult` but left 38 gameplay/rules stems and 9 presentation stems infallible.
  2. **Sibling sweep:** Audited all 85 `REQUIRED_STEMS` against live `assets/data/*.json` — confirmed exact required top-level keys and container types (`dict`/`list`/`str`/`num`) for all 38 gameplay/rules stems (`provinces`, `world_names`, `world_generation`, `world_map`, `combat_engine`, `combat_rules`, `combat_rankings`, `combat_reference_fighters`, `dao_do_tree`, `dao_do_masteries`, `dao_do_side_trees`, `items_artifacts`, `items_rarity`, `crafting_refining`, `character_attributes`, `character_elements`, `character_stat_labels`, `character_edges`, `tribulation_rules`, `creatures_linh_thu`, `creatures_linh_trung`, `events_budgets`, `quest_rules`, `npc_dialogue_lines`, `npc_relationships`, `sects_members`, `sects_teaching`, `economy`, `cave_abode`, `map_resources`, `map_works`, `province_buildings`, `travel_rules`, `session_actions`, `session_advisor`, `observer_mode`, `meta_codex`, `l10n_config`) and all 9 presentation stems (`audio_config`, `dao_do_edge_styles`, `dao_do_halos`, `sfx_recipes`, `tile_biome_art`, `ui_hud`, `ui_symbols`, `ui_terms`, `ui_windows`).
  3. **Structural fix design:** Create a compact declarative module `v2/crates/sim-data/src/stem_shapes.rs` (`<= 300` LOC, keeping all `ingest_*.rs` files well under `780` LOC) invoked from `GameData::ingest_stem` before each infallible `parse_*`, enforcing presence and exact JSON type (`Object`/`Array`/`Str`/`Number`/`Bool`) of every primary container/required field for all 47 stems (e.g., `combat_engine.{K,U,SUPP,BLOCK_UNIT,BUFF,DEBUFF,STATUS,TICK_TYPE,ELEM_TYPE}`, `combat_rankings.{data_version,anchors,ladders}`, `items_artifacts.{grades,tiers,bases,affixes}`, `dao_do_masteries.{budget_by_realm,classification,groups}`, `npc_dialogue_lines.{tones,tone_by_trait,address_table,lines}`, etc.).
- **Writable files:** `v2/crates/sim-data/src/{lib.rs,stem_shapes.rs,registry.rs}`
- **Mandatory P1 regression test (`v2/crates/sim-data/tests/wave15_1a_data_contracts.rs`):** Loop over ALL `85` `REQUIRED_STEMS`, replacing each stem in turn with `{"schema_version": 1}` and asserting `GameData::load` returns `Err(SimError::Invariant)`; plus wrong-typed primary container cases (`combat_engine` `K: null`, `U: "bad"`, `STATUS: []`, `combat_rankings` `anchors: 42`).

### P2 Findings (`1A`)

#### `RC1A-P2-01` `[PRE-EXISTING]` — `CastLifeEventsDef` / `CastLifeScenarioDef` invert v1 omitted defaults (`max_fires`, seasonal caps) and omit `same_sect` & `season`
- **Merged Raw IDs:** `R8_N02-P2-01`
- **Locations:** `v2/crates/sim-data/src/{defs_story.rs:352-383, ingest_story.rs:416-444}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `opt_u32` defaults omitted keys to `0`, which v1 (`s8_fast_cache.gd:422`, `cast_life_engine.gd:33-35,847,1124`) and v2 consumers (`sim-story/src/cast_life/{scenarios,arrivals}.rs`) interpret as unlimited (`max_fires == 0`) or disabled (`cap == 0`), inverting v1's omitted defaults (`1`, `4`, `2`).
  2. **Sibling sweep:** Checked all fields in `CastLifeEventsDef` and `CastLifeScenarioDef` against `s8_fast_cache.gd:380-428` — `same_sect` (default `false`) and `season` (default `-1`) were also dropped.
  3. **Structural fix design:** Add `pub same_sect: bool` and `pub season: i32` (`-1` default) on `CastLifeScenarioDef` (additive, `Default`-safe for `4A`); distinguish omitted vs explicit `0` in `parse_cast_life_events` so omitted `max_fires` -> `1`, omitted `max_scenarios_per_season` -> `4`, omitted `max_courtships_per_season` -> `2`, omitted `season` -> `-1`, while explicit `0` in JSON still decodes as `0`.
- **Writable files:** `v2/crates/sim-data/src/{defs_story.rs,ingest_story.rs}`

#### `RC1A-P2-02` `[REGRESSION]` — Case-sensitive `.json` suffix checks in `FsAssetSource`, `shard.rs`, and `l10n.rs` bypass NTFS dual-existence detection
- **Merged Raw IDs:** `R8_N02-P2-02`
- **Locations:** `v2/crates/sim-data/src/{loader_fs.rs:206,298, shard.rs:95, l10n.rs:78}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14 added NTFS case-insensitive dual-existence handling in `discover_active_stems` without updating `.ends_with(".json")` / `.strip_suffix(".json")` calls.
  2. **Sibling sweep:** Audited every `.json` suffix check across `sim-data/src/` (`loader.rs:277,318`, `loader_fs.rs:206,298`, `shard.rs:95`, `l10n.rs:78`).
  3. **Structural fix design:** Add `pub(crate) fn strip_json_suffix_ci(name: &str) -> Option<&str>` in `loader.rs` and call it uniformly at all 6 sites (`loader.rs`, `loader_fs.rs`, `shard.rs`, `l10n.rs`).
- **Writable files:** `v2/crates/sim-data/src/{loader.rs,loader_fs.rs,shard.rs,l10n.rs}`

#### `RC1A-P2-03` `[REGRESSION]` — `FsAssetSource::walk_canonical_within` omits `canon_root.is_dir()` check and fails open on regular-file roots and dangling-symlink `override_dir`
- **Merged Raw IDs:** `R8_N02-P2-03`
- **Locations:** `v2/crates/sim-data/src/loader_fs.rs:73-122, 146-189`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14 added `walk_canonical_within` and `scan_root_layer` separately; `scan_root_layer:185` checks `canon_root.is_dir()` while `walk_canonical_within` did not, and neither probed `symlink_metadata(root)` before treating `optional && NotFound` as absent.
  2. **Sibling sweep:** Checked all root-canonicalization entry points in `loader_fs.rs` (`walk_canonical_within`, `dir_candidates`, `scan_root_layer`).
  3. **Structural fix design:** Extract one `canonicalize_root_dir(root: &Path, optional: bool) -> SimResult<Option<PathBuf>>` helper that checks `symlink_metadata(root)` first (rejecting dangling symlinks even when `optional == true`), canonicalizes, and rejects `!canon.is_dir()` with `SimError::Invariant`; call it from both `walk_canonical_within` and `scan_root_layer`.
- **Writable files:** `v2/crates/sim-data/src/loader_fs.rs`

#### `RC1A-P2-04` `[PRE-EXISTING]` — Asymmetric sharded override isolation and manifest/layer TOCTOU let stray override shards splice into base manifests
- **Merged Raw IDs:** `R8_H02-P2-02`, `R8_H02-P3-05`
- **Locations:** `v2/crates/sim-data/src/{shard.rs:182-194,236-241, loader.rs, loader_fs.rs}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14 added `read_bytes_in_override` for `manifest_is_override == true`, leaving the `false` branch calling `read_bytes` (which checks override first) and calling `try_is_override_path` *after* `read_bytes(manifest_path)`.
  2. **Sibling sweep:** Checked both `MemoryAssetSource` and `FsAssetSource` plus `load_logical_stem` / `load_sharded_stem`.
  3. **Structural fix design:** Add `fn read_bytes_in_base(&self, logical_path: &str) -> SimResult<Vec<u8>>` to `AssetSource` (defaulting to `self.read_bytes` for external impls, implemented strictly against `self.files`/`self.base_dir` on `MemoryAssetSource` and `FsAssetSource`); determine `manifest_is_override = source.try_is_override_path(manifest_path)?` *before* reading `manifest_path`, and read manifest, `_meta.json`, and every shard strictly from that pinned layer.
- **Writable files:** `v2/crates/sim-data/src/{loader.rs,loader_fs.rs,shard.rs}`

#### `RC1A-P2-05` `[PRE-EXISTING]` — Residual fail-open validation gaps inside fallible `ingest_*` functions, secondary collections, and `load_checks.rs`
- **Merged Raw IDs:** `R8_N02-P2-04`, `R8_H02-P3-03`, `R8_H02-P3-04`
- **Locations:** `v2/crates/sim-data/src/{ingest_dao.rs,ingest_dao_pack.rs,ingest_world.rs,ingest_combat.rs,ingest_story.rs,ingest_social.rs,ingest_meta.rs,registry_ingest.rs,load_checks.rs}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14 hardened top-level primary arrays (`req_array`) while leaving nested maps, secondary collections, and optional numeric fields fail-open (`opt_str_ref`, `opt_opt_f64`, missing duplicate-numeric-ID checks, `check_version` vs `req_u32` float inconsistency).
  2. **Sibling sweep:** Audited all `ingest_*.rs` files and `load_checks.rs` against live `assets/data/*.json` — confirmed 0 live data violations (`world_provinces` 705/705 unique numeric IDs, `courtship_arcs` 12/12 unique IDs, `cast_life_events` 0 `year_min > year_max` or negative weights, `dynamic_ages.initial_era_id` matches an archetype).
  3. **Structural fix design:** Reject (a) non-string `dao.{edges,mods,nodes}_pack` when present, extra `:`/`\t` pack columns, and unknown `effect_tier`; (b) non-object/malformed `dao_do_map.starts` & non-2-elem `edges` & non-numeric `x`/`y`; (c) duplicate numeric `id` in `world_provinces`; (d) non-object values in `combat_effects.effects`, `combat_library.{arts,items,bases}`, `world_history.cast_builds`, `world_place_lore.places`, `vfx_recipes.*`, and non-array `combat_effects.effects[*].records`; (e) non-array or empty/duplicate IDs in `world_history.events`, `cast_life_events.{timed_arrivals,courtship_arcs}`; (f) negative/non-numeric weights when present and `year_min > year_max` (both `> 0`) in story/quest/trait templates; (g) float `1.0` in `req_u32` for version fields (aligning `check_version` and `req_u32` to strict integers on version keys); (h) empty `ambitions`/`archetypes` or invalid `initial_era_id` / missing required config sections in `check_social_and_ages_configs`.
- **Writable files:** `v2/crates/sim-data/src/{ingest_dao.rs,ingest_dao_pack.rs,ingest_world.rs,ingest_combat.rs,ingest_story.rs,ingest_social.rs,ingest_meta.rs,registry_ingest.rs,load_checks.rs}`

#### `RC1A-P2-06` `[PRE-EXISTING]` — `L10nOverlay` destroys authored `tone_by_trait` key order into alphabetical `BTreeMap` order
- **Merged Raw IDs:** `R8_N02-P2-05`, `R8_H02-P3-02` *(paired with `2A` `RC2A-P2-07` via `IC-W15-M1-01`)*
- **Locations:** `v2/crates/sim-data/src/l10n.rs:156-164`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `serde_json` without `preserve_order` sorts object keys alphabetically; Wave 14 fixed `GameData::load` (`canonicalize_dialogue_tone_order`) and duplicated a 37-element list in `sim-rules/bilingual_overlay.rs`, leaving `L10nOverlay` itself alphabetical (flowing into `sim-rules::text::tier2`).
  2. **Sibling sweep:** Checked all 147 live overlay JSONs across `l10n/{en,vi,zh_CN}/` — `npc_dialogue_lines.json` is the only overlay with order-sensitive object keys (`tone_by_trait`).
  3. **Structural fix design (`IC-W15-M1-01`):** Export `pub const CANONICAL_PERSONALITY_ORDER: &[&str; 37]` and `pub fn canonicalize_tone_by_trait_map` from `sim-data::l10n` (matching `traits.json["personality"]` order) and apply it inside `fetch_overlay` whenever `domain == "npc_dialogue_lines"`.
- **Writable files:** `v2/crates/sim-data/src/l10n.rs`

### P3 Findings (`1A`)

#### `RC1A-P3-01` `[REGRESSION]` — `Command::BarterCommit` `player_boot_lt` / `npc_boot_lt` reject explicit JSON `null`
- **Merged Raw IDs:** `R8_H01-P3-01` | **Location:** `v2/crates/sim-api/src/command.rs:410-417`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 annotated two non-`Option` `f64` fields with `#[serde(default)] #[ts(as = "Option<f64>", optional)]`, breaking `sim-api/src/lib.rs:5`'s `T | null` convention. (2) **Sibling sweep:** Python scan of all 17 `sim-api/src/*.rs` files confirmed `command.rs:412,416` are the only 2 `#[ts(as = ...)]` fields in the crate. (3) **Fix:** Add `deserialize_f64_or_null` helper mapping omitted or `null` to `0.0` with `#[ts(as = "Option<f64>", optional = nullable)]` (zero Rust caller signature churn).
- **Writable files:** `v2/crates/sim-api/src/command.rs` (+ `@ttd/bridge-types` regen)

#### `RC1A-P3-02` `[PRE-EXISTING]` — `BreakdownStep.source_key` omits `#[serde(default)]` unlike all 7 neighboring optional fields
- **Merged Raw IDs:** `R8_H01-P3-02` | **Location:** `v2/crates/sim-core/src/breakdown.rs:49`
- **Root-Cause Diagnosis:** (1) **Why:** Original struct added `#[serde(default)]` to trailing fields `[3..=9]` but missed `source_key` at `[2]`. (2) **Sibling sweep:** Scanned every `Option<T>` field across `sim-core/src/*.rs` — `breakdown.rs:49` is the sole omission. (3) **Fix:** Add `#[serde(default)]` on `BreakdownStep.source_key`.
- **Writable files:** `v2/crates/sim-core/src/breakdown.rs`

#### `RC1A-P3-03` `[REGRESSION]` — `is_windows_reserved_device_name` omits trailing-space trim before `.` and `CONIN$`/`CONOUT$`
- **Merged Raw IDs:** `R8_H02-P3-01` | **Location:** `v2/crates/sim-data/src/loader.rs:104-132`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 checked `seg.split('.').next()` without trimming trailing spaces (`"NUL .json"` -> `"NUL "`) and omitted `"CONIN$"`/`"CONOUT$"`. (2) **Sibling sweep:** Checked `sim-core/src/text_norm.rs` `WINDOWS_RESERVED` — `safe_slot_stem` strips spaces before checking, so only `loader.rs:104-132` is affected. (3) **Fix:** Use `base.trim_end_matches(' ')` and add `"CONIN$" | "CONOUT$"`.
- **Writable files:** `v2/crates/sim-data/src/loader.rs`

#### `RC1A-P3-04` `[REGRESSION]` — `l10n::validate_domain` weaker than `validate_stem`, `list_domains` emits `""` for `".json"`, and `fetch_overlay` ignores mismatched `locale`/`domain` headers
- **Merged Raw IDs:** `R8_N02-P3-01`, `R8_H02-P3-06` | **Location:** `v2/crates/sim-data/src/l10n.rs:72-80, 112-123, 156-164`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 added `validate_domain` without delegating to `validate_logical_path(domain)` (letting `"foo."` pass `validate_logical_path("l10n/en/foo..json")`!), left `list_domains` missing `!stem.is_empty()`, and skipped header checks. (2) **Sibling sweep:** Verified synthetic test fixtures (`loader_and_assets.rs:366`) omit optional `"locale"`/`"domain"` headers while all 147 live overlays carry them. (3) **Fix:** Call `validate_logical_path(domain)?` inside `validate_domain`, filter `!stem.is_empty()` in `list_domains`, and validate `"locale"`/`"domain"` in `fetch_overlay` **when present** against `(resolved.dir_name(), domain)`.
- **Writable files:** `v2/crates/sim-data/src/l10n.rs`

#### `RC1A-P3-05` `[REGRESSION]` — `GameDataSchemaSummary`, `WMetaAnchors`, and `ActiveFileSummary` derive `JsonSchema` without `serde::Serialize`
- **Merged Raw IDs:** `R8_N02-P3-02` | **Location:** `v2/crates/sim-data/src/{registry.rs:304-316, defs.rs:63-95}`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 added `GameDataSchemaSummary` for `schemars` without adding `serde::Serialize`. (2) **Sibling sweep:** Verified `GameDataSchemaSummary`, `WMetaAnchors`, and `ActiveFileSummary` are the exact 3 summary structs involved. (3) **Fix:** Derive `serde::Serialize` on all 3 structs.
- **Writable files:** `v2/crates/sim-data/src/{registry.rs,defs.rs}`

#### `RC1A-P3-06` `[PRE-EXISTING]` — `L10nOverlayLoader` lacks cache invalidation / `clear()` API
- **Merged Raw IDs:** `R8_N02-P3-03` | **Location:** `v2/crates/sim-data/src/l10n.rs:60-103`
- **Root-Cause Diagnosis:** (1) **Why:** Cache keyed only by `"{locale}:{domain}"` with no eviction method when callers swap `AssetSource`. (2) **Sibling sweep:** Checked all caching structs in `sim-data/src` — only `L10nOverlayLoader` holds a mutable cache. (3) **Fix:** Add `pub fn clear(&mut self)` and `pub fn invalidate(&mut self, locale: Locale, domain: &str) -> bool`.
- **Writable files:** `v2/crates/sim-data/src/l10n.rs`

#### `RC1A-P3-07` `[PRE-EXISTING]` — Seven v1 presentation/UI settings missing from `SettingsView` / `SettingsPatch` (`IC-W15-M1-SETTINGS`)
- **Merged Raw IDs:** `R8_C04-14` (accepted from M3/M4 `#297`/`#299`) | **Location:** `v2/crates/sim-api/src/settings.rs:12-189`
- **Root-Cause Diagnosis:** (1) **Why:** Original v2 `SettingsView` ported 16 settings from `assets/data/ui_windows.json:23-40` and omitted 7 pure presentation/UI preferences (`letter_hotkeys`, `vsync`, `fight_speed`, `fight_auto_pace`, `spirit_stone_format`, `new_player_hints`, `quiet_season_mode`). (2) **Sibling sweep:** Verified all 7 are pure presentation/UI settings (zero simulation state, 100% ADR-0007 compliant; `outliner_open` is tracked separately in `FrontendBlock`/`8A`). (3) **Fix:** Append all 7 fields with `#[serde(default = ...)]` on `SettingsView`, `#[serde(default)] #[ts(optional = nullable)]` on `SettingsPatch`, allowlist/clamp validation in `apply_patch` (`fight_speed ∈ {0.5, 1.0, 2.0, 4.0}`, `spirit_stone_format ∈ {"plain", "graded"}`, `quiet_season_mode ∈ {"toast", "modal"}`), and regenerate `@ttd/bridge-types`.
- **Writable files:** `v2/crates/sim-api/src/settings.rs` (+ `@ttd/bridge-types` regen)

### Cross-Lane Additive DTO Work & v1 Test Migration Folded into `1A`
- **Additive `sim-api` DTO contracts (`IC-W15-M1-C02A`, `IC-W15-M1-C02C`, `IC-W15-M4-01..06`):** `command.rs`, `view_character.rs`, `view_craft_abode.rs`, `view_world.rs`, `view_story.rs`, `lib.rs`, `view_w14_tests.rs` (or new `view_w15_tests.rs`), plus `@ttd/bridge-types` (`src/index.ts`, `src/generated/*.ts`, `dist/**`, `sim-api/bindings/`, `sim-core/bindings/`).
- **v1 Historical Test Migration Clusters (`M01–M03`, `21` v1 suites, all `<= 780` LOC):**
  - **`M01`:** `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` (~620 LOC — 8 v1 suites: companion/refining/talisman/diagram/named-items/stat-keys/masterworks lints).
  - **`M02`:** `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` (~580 LOC — 6 v1 suites: 1,694 provenance lore IDs, 106 EN/VI Tier-2 overlays, 6,051 `combat_effects` keys, glossary C1-C10, achievements catalogue).
  - **`M03`:** `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` (~560 LOC — 7 v1 suites: continent graph/28 routes/land_element_means, 80+14 tile secrets, 50 sects teaching & titles, 10 Great Projects, `character_edges`).

---

## 4. Sub-Lane `1B` — Verified Root Causes (`12` RCs: `4` P1, `5` P2, `3` P3) + `M21`

> **LOC Headroom Alert:** `save_world.rs` is at `763/780` (+17) and `ledger/mod.rs` is at `753/780` (+27). Extract any new validation helpers into `save_sparse_strict.rs` / `ledger/checked_math.rs` (or a new `save_world_verify.rs`) so zero files cross `780` LOC!

### P1 Findings (`1B`)

#### `RC1B-P1-01` `[REGRESSION]` — Strict MessagePack duplicate-key bypass via `MapKey::Str` vs `MapKey::Bin` (plus non-canonical `MapKey::Complex`)
- **Merged Raw IDs:** `R8_N06-P1-01`, `R8_H06-P3-2`
- **Locations:** `v2/crates/sim-session/src/save_sparse_strict.rs:17-28, 97-163, 238-260`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14's `save_sparse_strict.rs` separated `MapKey::Str(&[u8])` and `MapKey::Bin(&[u8])` into distinct variants, overlooking that `rmp-serde` decodes UTF-8 `Bin` keys through `StringVisitor::visit_bytes`, so `{Str("aa"): 1, Bin(b"aa"): 2}` silently overwrites `"aa"` in `serde_json::Value` and every string-keyed `OrdMap`/`BTreeMap`; meanwhile `MapKey::Complex` compared raw wire bytes rather than canonical values.
  2. **Sibling sweep:** Checked `save_sparse_strict.rs`, `save_sparse_session.rs`, `save_sparse_io_reader.rs`, and `import_json.rs` (JSON duplicate-key overwrite tracked in `RC1B-P2-04`).
  3. **Structural fix design:** Separate `scan_map_key` from `scan_value` inside `Scanner`: inside `scan_map`, reject `Bin` markers (`0xc4..=0xc6`) and complex (`Array`/`Map`) markers as map keys with `corrupt("invalid non-string/non-scalar map key")` (or unify `Str`/`Bin` into `MapKey::Bytes(&'a [u8])` and reject complex keys), while continuing to allow `Bin`/`Array`/`Map` in map *values* and arrays.
- **Writable files:** `v2/crates/sim-session/src/save_sparse_strict.rs`
- **Mandatory P1 regression test (`v2/crates/sim-session/tests/wave15_1b_save_codec_tests.rs`):** Assert both `{Str("aa"): 1, Bin(b"aa"): 2}` and `{Bin(b"aa"): 1, Str("aa"): 2}` fail closed with `SimError::SaveCorrupt` in Tag-2 and Tag-3 `RestOwned`, and `[fixint 1]` / `[uint8 1]` complex map keys fail closed.

#### `RC1B-P1-02` `[REGRESSION]` — `try_migrate_player` and `settle_player_fractional_remainder` bypass `2^53` exactness, breaking Formula H conservation and allowing player-balance lockup
- **Merged Raw IDs:** `R8_N06-P1-02`, `R8_H06-P1-1`, `R8_H06-P1-2`
- **Locations:** `v2/crates/sim-state/src/ledger/migrate.rs:119, 148-169, 230-245`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14 introduced `try_migrate_player` and `settle_player_fractional_remainder` using plain `checked_f64_{add,sub}` instead of `checked_player_{add,sub}`, allowing silent IEEE-754 rounding on `player_net` at `2^52`/`2^53`, silent pool credit loss above `2^53`, and absorbing NPC balances `> 2^53` into `player_balance` (wedging all subsequent player ops).
  2. **Sibling sweep:** Audited every `player_balance` and `player_net` mutation across `ledger/{mod,migrate,escrow,batch}.rs` — `migrate.rs` is the sole remaining bypass.
  3. **Structural fix design:** Route ALL `sim_player_bal` and `sim_player_net` updates in `try_migrate_player` and `settle_player_fractional_remainder` through `checked_player_add`/`checked_player_sub` (paired with `RC1B-P1-03`), and verify target pool credit exactness `((next_pool - cur_pool) - frac).abs() <= 1e-9` before committing.
- **Writable files:** `v2/crates/sim-state/src/ledger/migrate.rs`
- **Mandatory P1 regression test (`v2/crates/sim-state/tests/wave15_1b_ledger_and_import_tests.rs`):** Assert all 3 exact repros (`2^53` + `100` escrow + `1.0` NPC; `player_net = 2^52` + `0.25` frac; possessing NPC at `2^53 + 100.0`) fail closed with `Err(SimError::Invariant)`, leaving state unchanged and `ledger_gap() == 0.0`.

#### `RC1B-P1-03` `[REGRESSION]` — `checked_bounded_f64_add` fixed `1e-9` guard bricks player ops at `>= 2^25` (`33.5M`) after fractional succession AND silently drops `<= 1e-9` deltas at `2^53`
- **Merged Raw IDs:** `R8_N06-P1-03`, `R8_H06-P3-1`
- **Locations:** `v2/crates/sim-state/src/ledger/checked_math.rs:91-97`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14's `checked_bounded_f64_add` used an unscaled `roundtrip_err > 1e-9` test when `!both_whole`. At `|sum| >= 2^25` (`ulp = 7.45e-9`), normal half-ULP rounding (`3.725e-9`) after `settle_player_fractional_remainder` exceeds `1e-9` and bricks every subsequent `+1.0` transfer; conversely `2^53 + 1e-10 == 2^53` has `roundtrip_err = 1e-10 <= 1e-9` and silently absorbs 100% of `rhs`.
  2. **Sibling sweep:** Checked all helpers in `checked_math.rs` (`checked_f64_add`, `checked_bounded_f64_add`, `checked_counter_add`).
  3. **Structural fix design:** In `checked_bounded_f64_add`: (a) when `both_whole`, keep bit-exact `(sum - lhs) == rhs`; (b) when `!both_whole`, reject total absorption (`rhs != 0.0 && sum == lhs`) AND allow IEEE-754 rounding up to `let tol = (4.0 * f64::EPSILON * sum.abs().max(1.0)).min(1e-7);` (staying `100x` strictly tighter than Formula H's `1e-5` bound while eliminating the `2^25` bricking cliff up to `~2^35` stones).
- **Writable files:** `v2/crates/sim-state/src/ledger/checked_math.rs`
- **Mandatory P1 regression test (`v2/crates/sim-state/tests/wave15_1b_ledger_and_import_tests.rs`):** Assert `player_net = 33_554_431.0` -> `try_migrate_player` (NPC `1.3`) -> `settle_player_fractional_remainder` -> `+1.0` player transfer SUCCEEDS with `|ledger_gap()| < 1e-7`, AND `checked_player_add(2^53, 1e-10)` returns `Err`.

#### `RC1B-P1-04` `[PRE-EXISTING]` — Unchecked non-player source debit `(available - actual).max(0.0)` allows infinite stone duplication and breaks Formula H above `2^53`
- **Merged Raw IDs:** `R8_N06-P1-04`, `R8_H06-P2-1`
- **Locations:** `v2/crates/sim-state/src/ledger/{mod.rs:363-367,467-471, escrow.rs:38-48, batch.rs:91-101,328,356,448-458,581-591}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14 hardened player debits with `checked_player_sub` while leaving non-player debits as `(available - actual).max(0.0)`, so at `available >= 2^54` (`ulp >= 4.0`), debiting `1.0` leaves source unchanged while crediting destination/escrow/burned.
  2. **Sibling sweep:** Swept all 7 debit paths across `mod.rs`, `escrow.rs`, and `batch.rs`.
  3. **Structural fix design:** Add `checked_non_player_debit(available, actual, label) -> SimResult<f64>` in `checked_math.rs` failing closed when `actual > 0.0 && ((available - next) - actual).abs() > 1e-6` (and requiring exact `(available - next) == amt` for `hold_fee` whole-stone escrow); apply across all 7 non-player debit paths.
- **Writable files:** `v2/crates/sim-state/src/ledger/{checked_math.rs,mod.rs,escrow.rs,batch.rs}`
- **Mandatory P1 regression test (`v2/crates/sim-state/tests/wave15_1b_ledger_and_import_tests.rs`):** Assert `Npc` at `2^54` attempting `transfer(1.0 -> Player)`, `burn(1.0)`, `hold_fee(1)`, and `collect_in_npcs(1.0)` all return `Err(SimError::Invariant)` with `ledger_gap() == 0.0`.

### P2 Findings (`1B`)

#### `RC1B-P2-01` `[PRE-EXISTING]` — `decode_world_ttd2` omits `SaveMeta` header vs payload parity; `encode_world_ttd2` skips `audit_ledger_parity` & `player_id` parity (`IC-W15-M3-02`)
- **Merged Raw IDs:** `R8_N06-P2-01`, `R8_H06-P2-2`, `R8_C03-P3-3` (accepted from M2 `#295`/`#296`)
- **Locations:** `v2/crates/sim-session/src/save_world.rs:322-330, 367-495`, `v2/crates/sim-session/tests/adversarial_fuzz.rs:328-351`
- **Root-Cause Diagnosis:** (1) **Why:** `Sha256(compressed)` leaves `SaveMeta` unhashed; `save.rs:160` checked header parity while `save_world.rs` omitted it, and `encode_world_ttd2` omitted `audit_ledger_parity()` / `player_id` parity. (2) **Sibling sweep:** Coordinated `IC-W15-M3-02` with M3 `5B` (`save.rs` adds `meta.schema_version == 1` & `meta.year`); verified `adversarial_fuzz.rs:328-351` & `save_world.rs:583-596` fixtures. (3) **Fix:** Enforce `meta.season == owned.season`, `parse_godot_u64(&meta.seed) == Some(seed)`, `(meta.year == 0 || meta.year == owned.year)` in `decode_world_ttd2`; enforce `audit_ledger_parity()` and `session.player_id == ledger.player_id` in `encode_world_ttd2`; update `save_world.rs:583` internal test (use `encode_ttd2_raw`) and `adversarial_fuzz.rs:328` fixture (owned exclusively by `1B`). Keep `save_world.rs <= 780` LOC (extract helper to `save_sparse_strict.rs` if needed).
- **Writable files:** `v2/crates/sim-session/src/{save_world.rs,save_sparse_strict.rs}`, `v2/crates/sim-session/tests/adversarial_fuzz.rs`

#### `RC1B-P2-02` `[REGRESSION]` — `seed_imported_auction_escrow` skips stale `escrow_held == true` rejection when `reserved_listing_fee == 0` or omitted (plus `O(k^2)` lot dedup)
- **Merged Raw IDs:** `R8_N06-P2-02`, `R8_H06-P3-3`
- **Locations:** `v2/crates/sim-state/src/import_tables_v1_compat.rs:106-116, 141-175`
- **Root-Cause Diagnosis:** (1) **Why:** `if reserved_fee == 0 { continue; }` executed before `if already_held { return Err(...); }`, accepting phantom `escrow_held: true` lots with 0 backing hold. (2) **Sibling sweep:** Checked all branches in `seed_imported_auction_escrow` and `dedup_imported_auction_lot_ids`. (3) **Fix:** Move `if already_held` check BEFORE `if reserved_fee == 0 { continue; }`; maintain `next_suffix: OrdMap<String, usize>` for `O(k)` lot deduplication.
- **Writable files:** `v2/crates/sim-state/src/import_tables_v1_compat.rs`

#### `RC1B-P2-03` `[REGRESSION]` — `MoneyLedger::check_finite` skips strict non-negativity on `escrow_deposited`/`escrow_released`/`player_balance` & `<= 2^53` player bounds; empty `FeeLotKey("")` accepted
- **Merged Raw IDs:** `R8_N06-P2-03`, `R8_H06-P2-4`, `R8_N06-P3-01`
- **Locations:** `v2/crates/sim-state/src/ledger/{mod.rs:538,567-573, escrow.rs:16-102,179-185}`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 applied `balance()` (`-1e-6` dust tolerance) to `player_balance` (contradicting `settle_player_fractional_remainder`'s `bal < 0.0` check) and `finite()` instead of `non_negative()` to `escrow_deposited`/`escrow_released`, omitted `<= 2^53` player bounds, and never guarded `lot.0.is_empty()`. (2) **Sibling sweep:** Checked all fields in `check_finite` and all `FeeLotKey` entry points in `escrow.rs`. (3) **Fix:** Check `player_balance`, `escrow_deposited`, `escrow_released` with `non_negative`, require `player_balance <= MAX_EXACT_WHOLE_STONES_F64` and `player_net.abs() <= MAX_EXACT_WHOLE_STONES_F64`, and reject `lot.0.is_empty()` in `hold_fee`, `seed_escrow_hold`, and `check_escrow_invariant`.
- **Writable files:** `v2/crates/sim-state/src/ledger/{mod.rs,escrow.rs}`

#### `RC1B-P2-04` `[PRE-EXISTING]` — `import_godot_json_save` silently overwrites duplicate JSON keys
- **Merged Raw IDs:** `R8_H06-P2-3` | **Location:** `v2/crates/sim-state/src/import_json.rs:238-332`
- **Root-Cause Diagnosis:** (1) **Why:** Custom `Raw*Seed` visitors explicitly overwrote earlier duplicate entries instead of failing closed like TTD2 (`save_sparse_strict.rs`). (2) **Sibling sweep:** Checked all 4 visitors (`RawTableOrBadSeed`, `RawTablesOrBadSeed`, `RawDbOrBadSeed`, `RawSaveEnvelope`); verified `y200_prestate.json` has `0` duplicate keys. (3) **Fix:** Return `de::Error::custom(format!("duplicate key '{k}'"))` on any duplicate key in all 4 visitors.
- **Writable files:** `v2/crates/sim-state/src/import_json.rs`

#### `RC1B-P2-05` `[PRE-EXISTING]` — `settle_npc_baskets_and_stones_batch` silently swallows non-finite purses and player `transfer`/`burn` errors
- **Merged Raw IDs:** `R8_H06-P2-5` | **Location:** `v2/crates/sim-state/src/ledger/batch.rs:187-310`
- **Root-Cause Diagnosis:** (1) **Why:** Infallible `(f64, f64, Vec<f64>)` signature forced `.unwrap_or(0.0)` and silent `continue` on non-finite purses, unlike the 7 other fallible debit methods. (2) **Sibling sweep:** Checked all methods in `batch.rs` — `settle_npc_baskets_and_stones_batch` is the sole infallible debit method. (3) **Fix:** Add `pub fn try_settle_npc_baskets_and_stones_batch(...) -> SimResult<(f64, f64, Vec<f64>)>` failing closed on non-finite purses, `transfer`/`burn` errors, non-player debit loss (`RC1B-P1-04`), and `flush_fast` overflow, keeping the legacy wrapper delegating cleanly without breaking `sim-world`.
- **Writable files:** `v2/crates/sim-state/src/ledger/batch.rs`

### P3 Findings (`1B`)

#### `RC1B-P3-01` `[REGRESSION]` — `normalize_v1_agent_travel` and `normalize_imported_item` skip empty-string `""` canonical fields
- **Merged Raw IDs:** `R8_N06-P3-02` | **Location:** `v2/crates/sim-state/src/import_tables_v1_compat.rs:32-71`
- **Root-Cause Diagnosis:** (1) **Why:** Checked `.is_none_or(Value::is_null)` / `.is_none()` without treating whitespace/empty `""` strings as absent. (2) **Sibling sweep:** Checked `origin`, `dest`, `arrive_season`, and `template_id` normalizers. (3) **Fix:** Treat `Some(Value::String(s)) if s.trim().is_empty()` as absent in `normalize_v1_agent_travel` and check `rec.template_id.as_deref().is_none_or(|s| s.trim().is_empty())` in `normalize_imported_item`.
- **Writable files:** `v2/crates/sim-state/src/import_tables_v1_compat.rs`

#### `RC1B-P3-02` `[REGRESSION]` — `import_json.rs` skips key auditing on `rating_mirror_{pending,current}` and `0 <= session.season <= 3` check
- **Merged Raw IDs:** `R8_H06-P3-4` | **Location:** `v2/crates/sim-state/src/import_json.rs:365-425`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 allowlisted `rating_mirror_{pending,current}` without adding key audit or season range validation. (2) **Sibling sweep:** Checked all envelope fields audited in `import_json.rs:350-430`. (3) **Fix:** Audit `rating_mirror_{pending,current}` object keys when present and reject `!(0..=3).contains(&session.season)`.
- **Writable files:** `v2/crates/sim-state/src/import_json.rs`

#### `RC1B-P3-03` `[PRE-EXISTING]` — Dead NPC negative `linh_thach` silently zeroed; integer technique shorthand skips `_ab`/`_bn`/`_nm` expansion
- **Merged Raw IDs:** `R8_H06-P3-5` | **Location:** `v2/crates/sim-state/src/{import_tables.rs:171-178, hydrate_godot/person.rs:436-444}`
- **Root-Cause Diagnosis:** (1) **Why:** Dead non-player NPC branch discarded `lt` before checking `lt >= -1e-6`, and integer technique shorthand `continue`d before running `_ab`/`_bn`/`_nm` expansion. (2) **Sibling sweep:** Checked `import_tables.rs` currency readers and `hydrate_godot/person.rs` technique paths. (3) **Fix:** Reject `lt < -1e-6` before zeroing dead NPC `linh_thach` in `import_tables.rs`; let integer shorthand fall through to `_ab`/`_bn`/`_nm` expansion in `hydrate_godot/person.rs`.
- **Writable files:** `v2/crates/sim-state/src/{import_tables.rs,hydrate_godot/person.rs}`

### Cross-Lane Contracts & v1 Test Migration Folded into `1B`
- **`IC-W15-M2-02`:** `RatingPanelRecord.max_fights: i64` in `session_state.rs`, `"max_fights"` in `import_keys.rs`, Tag-3 bit `0x08` in `save_sparse_world.rs` (`rm & !0x0F`, backward-compat `0`).
- **`IC-W15-M3-03`:** `SessionState.{active_diagram_preset: String, next_fight_seq: u32}` in `session_state.rs`, trailing indices `39..=40` in `save_sparse_session.rs` (preserving 37- and 39-element `.ttd2` decode), and `ENVELOPE_KEYS` in `import_keys.rs`.
- **v1 Historical Test Migration Cluster (`M21`, `4` v1 suites, `<= 780` LOC):**
  - **`M21`:** `v2/crates/sim-state/tests/v1_migrated_world_db_property_and_compaction.rs` (~480 LOC — randomized secondary-index property test, cyclic item containment termination, lossless dead-stranger stub hydration & compaction).

---

## 5. Sub-Lane `2A` — Verified Root Causes (`20` RCs: `3` P1, `8` P2, `9` P3) + `M04–M07`

> **LOC Headroom Alert:** `stat_sheet.rs` (`776/780`, +4), `bilingual.rs` (`763/780`, +17), `prose_overlay.rs` (`754/780`, +26), and `stat_sheet_phases.rs` (`737/780`, +43) are tight. Keep edits net-neutral or move extracted helpers into `stat_sheet_meta.rs` (`147L`), `bilingual_compose.rs` (`228L`), and `prose_tables.rs` (`533L`) so zero files exceed `780` LOC!

### P1 Findings (`2A`)

#### `RC2A-P1-01` `[REGRESSION]` — Phù Bảo `map_engine_element` / `resolve_art_sealed_element` invents non-v1 element mappings (`shadow`/`void`/`blood`), misclassifying live `twin-shadow-fist` as Dark (`am`)
- **Merged Raw IDs:** `R8_N04-P1-1`, `R8_H04-P2-01`, `R8_H04-P3-01`
- **Locations:** `v2/crates/sim-rules/src/crafting/talismans_sealable.rs:6-8, 68-106, 168-174`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14's new `talismans_sealable.rs` expanded `CANONICAL_HV_ELEMENTS` from 10 to 12 (`+hu_khong, +huyet`) and added `"shadow" => "am"`, `"void" => "hu_khong"`, `"blood" => "huyet"`, diverging from `talismans.gd:53-66,2021-2037` and `combat_engine.json:CHARACTER_MODS.scope_element`, misclassifying live sealable art `twin-shadow-fist` (`tags: ["fist","summon","shadow","palm"]`) as `"am"` instead of `""`. Also `resolve_art_sealed_element` skipped `art.fields` fallback and `is_sealable_art` read `convert` only as a string (missing object `{"to": "soul", "share": 0.4}`).
  2. **Sibling sweep:** Exhaustively diffed all 668 arts in `assets/data/combat_library.json` against `talismans.gd:1906-2040`: exactly 4 mismatches (`twin-shadow-fist` live sealable; `blood-ink-writ`, `bloodletting-rite`, `debt-blade` currently blocked by `hp_cost`) and 1 object-`convert` art (`branding-seal`, currently blocked by `"soul"` tag).
  3. **Structural fix design:** Restrict `CANONICAL_HV_ELEMENTS` to the exact 10 oracle elements (`kim`, `moc`, `thuy`, `hoa`, `tho`, `bang`, `loi`, `phong`, `quang`, `am`); map `"dark" => "am"` only (remove `"shadow"`, `"void"`, `"blood"`); fall back to `art.fields.get("tags")` / `art.fields.get("element")` in `resolve_art_sealed_element`; inspect both string and `DataVal::Map["to"]` for `convert` in `is_sealable_art`.
- **Writable files:** `v2/crates/sim-rules/src/crafting/talismans_sealable.rs`
- **Mandatory P1 regression test (`v2/crates/sim-rules/tests/wave15_2a_rules_regressions.rs`):** Assert `resolve_art_sealed_element` returns `""` on `twin-shadow-fist`, matches `talismans.gd:2021-2037` across all 668 live arts (`0` diffs), resolves fields-only `CombatArtDef`, and rejects map-typed `convert: {"to": "soul"}` even without a `"soul"` tag.

#### `RC2A-P1-02` `[REGRESSION]` — `ctx.is_mourning` leaks `slots["mem_kind"] == "bereavement"` onto non-`memory_entry` events, hijacking inflections/codas and leaving `suppress_bereavement` dead code
- **Merged Raw IDs:** `R8_N04-P1-2`
- **Locations:** `v2/crates/sim-rules/src/text/{prose.rs:469, prose_overlay.rs:482-492,544-549, prose_tables.rs:501}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14 changed `prose.rs:469` to `comp_id == "tie_end" || is_mourn_tok(kind) || is_mourn_tok(mem_kind)` without restricting `mem_kind` to `comp_id == "memory_entry"` (oracle `prose_composer.gd:3251-3258`), causing any actor carrying a prior bereavement memory to get mourning inflections & somber codas on weddings, victories, and milestones, and making `prose_overlay.rs:544`'s `suppress_bereavement` unreachable.
  2. **Sibling sweep:** Audited all `mem_kind` checks in `prose.rs`, `prose_overlay.rs`, and `prose_tables.rs` (folding `prose_tables.rs:522` `SETBACK_KINDS` on `ctx.kind` into `RC2A-P3-07`).
  3. **Structural fix design:** Set `is_mourning: comp_id == "tie_end" || (comp_id == "memory_entry" && is_mourn_tok(mem_kind)) || (comp_id != "memory_entry" && is_mourn_tok(raw_kind))` matching `prose_composer.gd:3251-3258` so past-memory `mem_kind` never hijacks unrelated events while `suppress_bereavement` cleanly suppresses stale bereavement inflections.
- **Writable files:** `v2/crates/sim-rules/src/text/{prose.rs,prose_overlay.rs,prose_tables.rs}`
- **Mandatory P1 regression test (`v2/crates/sim-rules/tests/wave15_2a_rules_regressions.rs`):** Assert `coloc_bond` (`outcome="dao_lu"`) and `coloc_duel` (`outcome="victory"`) carrying `slots["mem_kind"] = "bereavement"` do NOT select bereavement inflections or somber codas, while `memory_entry` (`mem_kind="bereavement"`) and `tie_end` DO.

#### `RC2A-P1-03` `[REGRESSION]` — `{realm}` never resolved from `records.realms`, missing `records.defaults` aborts fallbacks, `{title}` misses `lineage` fallback, and `en_PSEUDO` skips `sanitize()` leaking raw `{token}`
- **Merged Raw IDs:** `R8_N04-P1-3`, `R8_H04-P3-06`
- **Locations:** `v2/crates/sim-rules/src/text/{prose.rs:545-566, prose_overlay.rs:245-345}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14's `prose_overlay.rs` omitted `records.realms` lookup for `{realm}` (breaking live `cores_memory_entry.realm_breakthrough`), early-returned if `records.defaults` was absent (making `default_slot_fallback` unreachable), omitted `{title} -> lineage` fallback, skipped `sanitize()` completely in `en_PSEUDO` (diverging from `prose_composer.gd:4114-4195`), and missed `("; ;", ";")`.
  2. **Sibling sweep:** Checked `bilingual.rs:492-497` (`en_PSEUDO` dialogue skipping `tidy_line`, tracked in `RC2A-P3-08`).
  3. **Structural fix design:** Resolve `{realm}` from `records.realms[realm_id]` before fallback; fall back empty `{title}` to `slots["lineage"]`; treat `records.defaults` as `Option<&OrdMap>` so `default_slot_fallback` always runs; add `sanitize_with_mode(text, is_pseudo)` called for BOTH normal and `en_PSEUDO` (stripping unfilled `{token}`s and normalizing whitespace/punctuation including `"; ;" -> ";"` in `en_PSEUDO`, skipping only EN article grammar & trailing period).
- **Writable files:** `v2/crates/sim-rules/src/text/{prose.rs,prose_overlay.rs}`
- **Mandatory P1 regression test (`v2/crates/sim-rules/tests/wave15_2a_rules_regressions.rs`):** Assert `memory_entry` (`mem_kind="realm_breakthrough"`, `realm_id="ket_dan"`) substitutes localized realm label in EN & VI, `en_PSEUDO` with unfilled `{old_trait}` emits zero `{`/`}`, minimal overlay without `records.defaults` still fills defaults, and `{title}` falls back to `lineage`.

### P2 Findings (`2A`)

#### `RC2A-P2-01` `[PRE-EXISTING]` — `cong_phap::technique_entry` fabricates usable Tier-0 technique on `def: None` (+ missing `unlocked_abilities_with_gd` re-export & hardcoded Cap #6)
- **Merged Raw IDs:** `R8_N03-P2-01`, `R8_N03-P3-02`, `R8_H03-P3-03`, `R8_H03-P3-04`
- **Locations:** `v2/crates/sim-rules/src/cultivation/{cong_phap.rs:261-299, cong_phap_progress.rs:310-345, mod.rs:22-25}`
- **Root-Cause Diagnosis:** (1) **Why:** `technique_entry` fabricated a neutral Tier-0 1-layer view on `def: None`, contradicting `technique_entry_with_gd`, `add_mastery`, `unlocked_abilities`, and `season_tick_inner`; Wave 14 forgot to re-export `unlocked_abilities_with_gd` in `cultivation/mod.rs`. (2) **Sibling sweep:** Grep of all workspace callers of `technique_entry(` found `sim-session/src/actions/turn_cult_manuals.rs:421` — locked in `IC-W15-M1-02` for `5A`. (3) **Fix:** Require `let def = val.def.as_deref()?;` in `technique_entry`; re-export `unlocked_abilities_with_gd` in `cultivation/mod.rs`; add `unlocked_abilities_with_cfg(person, cfg, gd)` honoring `cfg.second_main_capability`.
- **Writable files:** `v2/crates/sim-rules/src/cultivation/{cong_phap.rs,cong_phap_progress.rs,mod.rs}`

#### `RC2A-P2-02` `[PRE-EXISTING]` — `apply_phase7_items` gates `ctx.side_tree_item_mods` on `!ctx.items.is_empty()` instead of `!ctrl.used.is_empty()`
- **Merged Raw IDs:** `R8_H03-P2-01` | **Location:** `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:485-487, 567-569`
- **Root-Cause Diagnosis:** (1) **Why:** Original port applied `side_tree_item_mods` unconditionally whenever `ctx.items` was non-empty, diverging from `stat_sheet.gd:673-685,770-805`. (2) **Sibling sweep:** Checked `rules_core_tests.rs:377` (has `i1` in `ctrl.used`) and `fight_compile_sheet.rs:615` (`collect_side_tree_item_mods`). (3) **Fix:** Gate `for m in ctx.side_tree_item_mods` behind `if !ctrl.used.is_empty()`.
- **Writable files:** `v2/crates/sim-rules/src/character/stat_sheet_phases.rs`

#### `RC2A-P2-03` `[REGRESSION]` — `StatSheet::{total_except_kind, total_except_kinds}` return corrupted totals in release builds for unsupported `ModKind` in numeric mode
- **Merged Raw IDs:** `R8_H03-P2-02` | **Location:** `v2/crates/sim-rules/src/character/stat_sheet.rs:468-521`
- **Root-Cause Diagnosis:** (1) **Why:** Numeric mode tracked only 2 hardcoded kind maps (`Item`, `ItemSideTree`) behind a `debug_assert!` that strips out in release builds. (2) **Sibling sweep:** Audited all 10 `ModKind` variants (`stat_sheet.rs:33-57`). (3) **Fix:** Replace the 2 special maps with `[OrdMap<String, i64>; ModKind::COUNT]` (zero heap alloc for unused kinds), making `total_except_kind` and `total_except_kinds` exact for every `ModKind` in both debug and release (keep `stat_sheet.rs <= 780` LOC by moving `ModKind::index()` to `stat_sheet_meta.rs`).
- **Writable files:** `v2/crates/sim-rules/src/character/{stat_sheet.rs,stat_sheet_meta.rs}`

#### `RC2A-P2-04` `[REGRESSION]` — Macro prose event classification drift (`ruin_deepened`/`sect_schism` forced `"somber"`; `ht_ascended`/`ht_fallen` marked impersonal)
- **Merged Raw IDs:** `R8_N04-P2-1`, `R8_H04-P3-04` | **Locations:** `v2/crates/sim-rules/src/text/{prose.rs:470, prose_tables.rs:5-31,103-108,502, prose_overlay.rs:85,142}`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 merged `_MACRO_COMP_IDS` and `_IMPERSONAL_MACRO_COMP_IDS` into one constant and mapped all `RUIN_CODA_COMP_IDS` to `non_personal_ruin_or_fall` -> `"somber"`. (2) **Sibling sweep:** Verified all 12 macro event IDs against `prose_composer.gd:416-440, 2383`. (3) **Fix:** Split `MACRO_COMP_IDS` (includes `ht_ascended`/`ht_fallen`, excludes `sect_war`/`sect_war_battle`) from `IMPERSONAL_MACRO_COMP_IDS` (excludes `ht_ascended`/`ht_fallen`, includes `sect_war`/`sect_war_battle`), and restrict `non_personal_ruin_or_fall` to `ruin_formed | sect_shattered` + `great_power_shift` fall/shattered kinds.
- **Writable files:** `v2/crates/sim-rules/src/text/{prose.rs,prose_tables.rs,prose_overlay.rs}`

#### `RC2A-P2-05` `[REGRESSION]` — Single-locale prose heuristics miss 60/60 live VI fronted clauses and break EN↔VI clause-index parity
- **Merged Raw IDs:** `R8_N04-P2-2`, `R8_H04-P2-03` | **Locations:** `v2/crates/sim-rules/src/text/{prose.rs,prose_tables.rs:369-450,prose_overlay.rs:99-111,157-160,712-719,prose_core_select.rs:141-175,369-382}`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 ported `FRONTED_LEADS` with English words only and filtered `cores_ruin_formed`, `codas`, and `coda_leads` using only the active locale instead of checking active + peer EN templates (`prose_composer.gd:1197,1595`). (2) **Sibling sweep:** Scanned all EN+VI `cores_*`, `codas`, and `coda_leads` banks — 60/60 VI fronted cores missed, 8/10 `cores_ruin_formed` and 12/13 `codas` sub-banks drifted. (3) **Fix:** Add Vietnamese fronted-clause leads (`"khi "`, `"sau khi "`, `"trước khi "`, `"từ chối "`, `"bị "`, `"giữa "`, `"dưới "`, etc. covering all 60/60 live VI fronted cores) to `core_has_fronted_clause`, and expose `render_event_with_peer` so EN+VI symmetric pool filtering yields identical indices across locales.
- **Writable files:** `v2/crates/sim-rules/src/text/{prose.rs,prose_tables.rs,prose_overlay.rs,prose_core_select.rs}`

#### `RC2A-P2-06` `[REGRESSION]` — `ProseFilterContext` omits `slots["lethal"] == "true"`, breaking `is_violent_beat`, `somber_coda`, and `martial_coda`
- **Merged Raw IDs:** `R8_N04-P2-3` | **Location:** `v2/crates/sim-rules/src/text/prose.rs:224-243, 300-352, 454-470`
- **Root-Cause Diagnosis:** (1) **Why:** `render_event` computed `lethal` from `slot_truthy(slots, "lethal")` at line 454 but never stored it on `ProseFilterContext`. (2) **Sibling sweep:** Verified `mood_of` (`prose_tables.rs:464`) already checks `slot_truthy(slots, "lethal")`, leaving only `ProseFilterContext` consumers (`is_violent_beat`, `somber_coda`, `martial_coda`). (3) **Fix:** Add `pub lethal: bool` to `ProseFilterContext`, set it from `lethal`, and honor `ctx.lethal` in all 3 filter sites.
- **Writable files:** `v2/crates/sim-rules/src/text/prose.rs`

#### `RC2A-P2-07` `[REGRESSION]` — `resolve_dialogue_tone` breaks `traits.json["personality"]` canonical order on uncanonicalized `NpcDialogueLinesDef` + unreachable dead loop
- **Merged Raw IDs:** `R8_N04-P2-4` *(paired with `1A` `RC1A-P2-06` via `IC-W15-M1-01`)* | **Locations:** `v2/crates/sim-rules/src/text/{bilingual.rs:85-107, bilingual_overlay.rs:14-69, tier2.rs:481-493}`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 iterated `dl.tone_by_trait.iter()` directly (relying on pre-canonicalization) and left an unreachable second loop at `bilingual.rs:99-105`, while duplicating `CANONICAL_PERSONALITY_ORDER` in `bilingual_overlay.rs`. (2) **Sibling sweep:** Checked `bilingual.rs`, `bilingual_overlay.rs`, and `tier2.rs::merge_dialogue_overlay_doc`. (3) **Fix:** Import `sim_data::l10n::CANONICAL_PERSONALITY_ORDER` (`IC-W15-M1-01`), iterate it first in `resolve_dialogue_tone` (then fallback to any custom keys), delete the dead second loop and duplicate array, and canonicalize `tone_by_trait` in `tier2::merge_dialogue_overlay_doc`.
- **Writable files:** `v2/crates/sim-rules/src/text/{bilingual.rs,bilingual_overlay.rs,tier2.rs}`

#### `RC2A-P2-08` `[REGRESSION]` — `plan_refine` prints caller's `{realm_idx}` instead of required `req.tier` in `"realm_too_low"` and inverts v1 gate precedence for `OP_TEMPER_B` & `OP_NAMED`
- **Merged Raw IDs:** `R8_N04-P2-6`, `R8_H04-P2-02`, `R8_H04-P3-02` | **Location:** `v2/crates/sim-rules/src/crafting/refinery.rs:469-560`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 added `OP_TEMPER_B`, `realm_too_low`, and `OP_NAMED` gates in the wrong order and interpolated `{realm_idx}` instead of `req.tier` in line 514. (2) **Sibling sweep:** Checked all `CraftPlan::refused` messages and gate orders in `refinery.rs` against `refinery.gd:1851-1856,2603-2678`. (3) **Fix:** Format `format!("tier {} refining requires realm {}+", req.tier, req.tier)`; check `OP_NAMED` `tier_below_blueprint_min` before `realm_too_low`, and check `OP_TEMPER_B` `realm_too_low` -> `skill_too_low` -> `max_grade`/`tier_ceil` -> `grade_cap_reached`.
- **Writable files:** `v2/crates/sim-rules/src/crafting/refinery.rs`

### P3 Findings (`2A`)

#### `RC2A-P3-01` `[PRE-EXISTING]` — Effect source labels strip `" (Vietnamese)"` gloss, `apply_phase8_post_item_sheet_from` allocates in numeric mode, and `mastery_fx` runs before `way_fx`
- **Merged Raw IDs:** `R8_N03-P3-01`, `R8_H03-P3-02` | **Location:** `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:97-99,260-270,613-643`
- **Root-Cause Diagnosis:** (1) **Why:** Formatted `{prefix}: {base}` instead of `{prefix}: {ename}` (matching `stat_sheet.gd:446,517`), omitted `is_numeric_mode()` guard in `apply_phase8_post_item_sheet_from`, and merged `mastery_fx` before `way_fx` (inverted vs `stat_sheet.gd:691-696`). (2) **Sibling sweep:** Checked all Phase 3–8 effect attribution sites (`stat_sheet.rs:614` already uses full name). (3) **Fix:** Format `{prefix}: {ename}`, skip source alloc in numeric mode, and execute `held_fx -> way_fx -> mastery_fx`.
- **Writable files:** `v2/crates/sim-rules/src/character/stat_sheet_phases.rs`

#### `RC2A-P3-02` `[REGRESSION]` — `linh_can::area_scales(..., AREA_VARIANT, ...)` depends on `gd.character_elements.variants` instead of checking `lc.variants` directly
- **Merged Raw IDs:** `R8_N03-P3-03` | **Location:** `v2/crates/sim-rules/src/character/linh_can.rs:351-355, 381-398`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 merged `AREA_VARIANT` into `AREA_ELEMENT` instead of checking `lc.variants.contains_key(*el)` directly as `dao_do_tree.gd:506-516` and `dao/tree.rs:535` do. (2) **Sibling sweep:** Checked all 5 `AREA_*` arms in `linh_can.rs:349-379`. (3) **Fix:** Give `AREA_VARIANT` its own match arm reading `lc.variants.contains_key(*el)` directly.
- **Writable files:** `v2/crates/sim-rules/src/character/linh_can.rs`

#### `RC2A-P3-03` `[REGRESSION]` — Empty/partial `GameData` fallbacks default to `0.0` in `linh_luc` (Cap #4), `attempt.rs` (Caps #22/#23), `CongPhapConfig`, and `realm_mult`
- **Merged Raw IDs:** `R8_N03-P3-04`, `R8_N03-P3-05`, `R8_H03-P3-10` | **Locations:** `v2/crates/sim-rules/src/{character/rules.rs:225-231,291-310, cultivation/attempt.rs:220-261, cultivation/cong_phap.rs:88-104}`
- **Root-Cause Diagnosis:** (1) **Why:** Newly added Cap #4/#22/#23 helpers passed `0.0` defaults (producing negative `q_retry = -0.02`), `CongPhapConfig::from_game_data` collapsed slug `max_realm` to `0` without `gd.realms`, and `realm_mult` skipped `idx.min(gd.realms.len() - 1)` clamping. (2) **Sibling sweep:** Audited all `capability_param_f64` and `derived_f64` fallbacks across `character/rules.rs`, `cultivation/attempt.rs`, and `items/slots.rs` (folding `cap2_slots`/`cap3_slots` `1.0` default into `IC-W15-M2-01`). (3) **Fix:** Supply live defaults (`0.20`, `0.15`, `0.10`, `10.0`, `0.05`, realm lifespans `[120,200,500,1000,2000]`), clamp `q_retry.max(0.0)`, fall back `tier_max_realm` to `d.tier_max_realm[tier_idx]`, and clamp `idx` in `realm_mult`.
- **Writable files:** `v2/crates/sim-rules/src/{character/rules.rs,cultivation/attempt.rs,cultivation/cong_phap.rs}`

#### `RC2A-P3-04` `[REGRESSION]` — `extra_art_slots` uses truncating `as i64`, `quest_boons` label prefers `source` over `title`, and `SheetContext` uses `!= 0.0` sentinels
- **Merged Raw IDs:** `R8_H03-P3-01`, `R8_H03-P3-05`, `R8_H03-P3-06` | **Locations:** `v2/crates/sim-rules/src/character/{stat_sheet.rs:181-185, stat_sheet_phases.rs:347-392,494,688-693}`
- **Root-Cause Diagnosis:** (1) **Why:** `gmath::floori` was dropped on `extra_art_slots` (sibling `fight_compile_sheet.rs:646` routed to `5C` via `IC-W15-M1-02`), `apply_nested_mods_val` put `source` ahead of `title` for `QuestBoon`, and `cap{2,13,17}` overrides used `0.0` sentinel. (2) **Sibling sweep:** Confirmed `0` external crates construct `SheetContext` with `cap{2,13,17}` fields. (3) **Fix:** Restore `gmath::floori`, prioritize `title -> quest_id -> source` when `kind == ModKind::QuestBoon`, and switch the 3 capability override fields on `SheetContext` to `Option<f64>`.
- **Writable files:** `v2/crates/sim-rules/src/character/{stat_sheet.rs,stat_sheet_phases.rs}`

#### `RC2A-P3-05` `[PRE-EXISTING]` — Minor `traits.rs`, `mastery.rs`, `allocator.rs`, and `rules_wave14_tests.rs` parity nits
- **Merged Raw IDs:** `R8_H03-P3-07`, `R8_H03-P3-08`, `R8_H03-P3-09`, `R8_H03-P3-11`, `R8_H03-P3-12`
- **Locations:** `v2/crates/sim-rules/src/{character/traits.rs:225-230,400-409, dao/mastery.rs:663-668, dao/allocator.rs:618-634}`, `v2/crates/sim-rules/tests/rules_wave14_tests.rs:243`
- **Root-Cause Diagnosis:** (1) **Why:** Minor oracle divergences in talent tier-name clamping (`names.len()` vs `tiers.len()` -> fallback to trait name), unused `boon`/`cost` parse on talent tiers, unprioritized 5-key fallback loop in `offense_group_from_scope`, deprecated legacy `allocate_npc_masteries`, and stale `330 / 668` doc comment. (2) **Sibling sweep:** Verified all live data (`0` diffs on 863 clusters, `0` talent traits with mismatched lengths). (3) **Fix:** Align `traits.rs` and `mastery.rs` to oracle, deprecate legacy `allocate_npc_masteries` in favor of `allocate_npc_masteries_scored`, and fix doc comment `330 -> 308`.
- **Writable files:** `v2/crates/sim-rules/src/{character/traits.rs,dao/mastery.rs,dao/allocator.rs}`, `v2/crates/sim-rules/tests/rules_wave14_tests.rs`

#### `RC2A-P3-06` `[REGRESSION]` — `talismans::plan_draw` Phù Bảo gate order, `-1` sentinel, & `known_pattern: None`; `RefineRequest::furnace_level_eff` alias on `OP_COMMISSION`
- **Merged Raw IDs:** `R8_N04-P3-1`, `R8_H04-P3-03` | **Locations:** `v2/crates/sim-rules/src/crafting/{talismans.rs:385-488, refinery.rs:72,314-318}`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14 added `is_sealable_art` / `invalid_tier` ahead of `realm_too_low`, permitted `-1` for Phù Bảo, checked `known_pattern == Some(false)` instead of rejecting `None` on pattern-required draws, and reused `furnace_level_eff` as `forge_level` in `OP_COMMISSION`. (2) **Sibling sweep:** Checked `sim-session` callers (`refining_talisman.rs:265` calls `commission_success_chance` directly; `rules_crafting_tests.rs` / `rules_wave14_tests.rs` pass `known_pattern`). (3) **Fix:** Reorder Phù Bảo gates (`realm_too_low` -> `invalid_tier` rejecting `-1` -> `skill_too_low` -> `pattern_required` -> `is_sealable_art`) matching `talismans.gd:2118-2145`, treat `known_pattern: None` conservatively where `requires_pattern` is true (updating any test fixture that omitted it), and add `pub forge_level_eff: Option<i64>` on `RefineRequest`.
- **Writable files:** `v2/crates/sim-rules/src/crafting/{talismans.rs,refinery.rs}`

#### `RC2A-P3-07` `[REGRESSION]` — `prose_overlay` omits `item_embeds_loc` wrapper suppression & `grammars.macro` fallback; `mood_of` checks `SETBACK_KINDS` on `ctx.kind`
- **Merged Raw IDs:** `R8_N04-P3-2`, `R8_H04-P3-05`, `R8_H04-P3-07` | **Locations:** `v2/crates/sim-rules/src/text/{prose_overlay.rs:387-425, prose_tables.rs:522-523}`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14's `prose_overlay.rs` / `prose_tables.rs` omitted `item_embeds_loc` (`prose_composer.gd:1656-1668`), `grammars.macro` fallback (`:1792`), and over-matched `SETBACK_KINDS` against `ctx.kind` (`:2368`). (2) **Sibling sweep:** Audited `wrap_kind`, `pick_grammar`, and `mood_of`. (3) **Fix:** Suppress `place`/`sect` wrap when `{item}` embeds `place`/`sect`; fall back to `grammars.macro` when `{inflect` filter empties pool on impersonal macro; check `SETBACK_KINDS` against `ctx.outcome` only (plus `memory_entry` `mem_kind`).
- **Writable files:** `v2/crates/sim-rules/src/text/{prose_overlay.rs,prose_tables.rs}`

#### `RC2A-P3-08` `[REGRESSION]` — `en_PSEUDO` dialogue skips `tidy_line`, fallback `"senior"` self-address omits elder/high-realm forms, case-sensitive `locale`, and `tier2` `zh_CN` merge guard
- **Merged Raw IDs:** `R8_N04-P3-3`, `R8_N04-P3-5`, `R8_H04-P3-08` *(note: `bilingual.rs:324-328` per-request `en` fallback for missing `zh_CN` entries is intentional per `bilingual_overlay.rs:94`)*
- **Locations:** `v2/crates/sim-rules/src/text/{bilingual.rs:322-334,492-497, bilingual_address.rs:131,197,349-365, tier2.rs:377-385}`
- **Root-Cause Diagnosis:** (1) **Why:** `is_pseudo` bypassed `tidy_line`, `row_defaults_for_lang` returned flat `"ta"`/`"我"` when `"senior"` row was absent, `locale.starts_with(...)` lacked trim/lowercase, and `merge_dialogue_overlay_doc` inferred `zh_CN` from optional metadata keys. (2) **Sibling sweep:** Checked all locale comparisons in `text/*.rs`. (3) **Fix:** Run `tidy_line` on `en_PSEUDO`, trim/lowercase `locale`, compute elder/high-realm `"senior"` fallback defaults in `bilingual_address.rs`, and pass/guard `is_zh` explicitly in `merge_dialogue_overlay_doc`.
- **Writable files:** `v2/crates/sim-rules/src/text/{bilingual.rs,bilingual_address.rs,tier2.rs}`

#### `RC2A-P3-09` `[PRE-EXISTING]` — `plan_plant_seed_gd` overrides explicitly empty `seed_rarity_by_realm: []` with `[3, 4, 5, 6, 6]`
- **Merged Raw IDs:** `R8_N04-P3-4` | **Location:** `v2/crates/sim-rules/src/crafting/herbs.rs:302-310`
- **Root-Cause Diagnosis:** (1) **Why:** `.filter(|v| !v.is_empty())` conflated configured `[]` with missing key, contradicting `is_seed_allowed_at_realm` and `herb_field.gd:63`. (2) **Sibling sweep:** Checked `herbs.rs` config lookups. (3) **Fix:** Drop `.filter(|v| !v.is_empty())` so configured `[]` returns `"seed_too_rare"` while absent key defaults to `[3, 4, 5, 6, 6]`.
- **Writable files:** `v2/crates/sim-rules/src/crafting/herbs.rs`

### Cross-Lane Contracts & v1 Test Migration Folded into `2A`
- **`IC-W15-M1-C02B`:** `LinhCan::awakening_pass(&mut self, gd, rng) -> Vec<String>` + `to_json()` in `v2/crates/sim-rules/src/character/linh_can.rs`.
- **`IC-W15-M2-01`:** `EquipConfig::from_game_data` defaults `cap2_slots` and `cap3_slots` to `1.0` in `v2/crates/sim-rules/src/items/slots.rs:120-121`.
- **v1 Historical Test Migration Clusters (`M04–M07`, `35` v1 suites, all `<= 780` LOC):**
  - **`M04`:** `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` (~660 LOC — 8 v1 suites: Đạo Đồ v5 full BFS reachability, 863/863 masteries, 301-way lint, `#6496 Spirit Garden`/`Alchemist's Heart`/`Earth Vein Tap`).
  - **`M05`:** `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` (~640 LOC — 11 v1 suites: Linh Căn birth/land/road-purity/change, Traits v2, StatSheet curves, C1 soft-knee overflow).
  - **`M06`:** `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` (~660 LOC — 11 v1 suites: Refining/Talisman Formula J anti-arbitrage, 50k Formula H conservation, Herb Formula B, EquipSlots).
  - **`M07`:** `v2/crates/sim-rules/tests/v1_migrated_prose_and_dialogue_lint.rs` (~660 LOC — 5 v1 suites: ProseComposer EN/VI parity, 2,500-event entropy `>= 0.87/0.88`, anti-leak lint, 12-row address register).

---

## 6. Sub-Lane `2B` — Verified Root Causes (`10` RCs: `5` P1, `4` P2, `1` P3) + `M08–M09`

> **Oracle Lock & LOC Headroom Alert:** Every `2B` fix MUST keep all `379/379` `combat_vectors.json` vectors bit-identical! Watch tight files: `engine/pulse.rs` (`774/780`, +6), `compiler/constants.rs` (`753/780`, +27), `effects/actions_advanced.rs` (`746/780`, +34), `compiler/build_compile.rs` (`706/780`, +74).

### P1 Findings (`2B`)

#### `RC2B-P1-01` `[PRE-EXISTING]` — Infinite loop / `i64` overflow in `Fight::act` (`basic_ready` loop) when `slow() <= 0.0` (`TimerResist > 100%`) or `basic_cd` divides by `<= 0.0`
- **Merged Raw IDs:** `R8_N05-F-01`, `R8_H05-P3-4`
- **Locations:** `v2/crates/sim-combat/src/{engine/state_ops.rs:440-471, engine/act.rs:212-232, effects/actions_core.rs:505}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `slow()` and `exec_timer` omitted `.max(0.0)` on `1.0 - (tr_base + tr_m) / 100.0` (unlike `act.rs:438`, `statuses.rs:479`, `actions_advanced.rs:103`), `basic_cd` omitted `.max(0.01)` on denominator (unlike `art_speed:437`), and `basic_ready += gmath::ms(bcd)` allowed `<= 0` step, causing an infinite loop when `timer_resist > 100%` + `Slowed` or `basic_speed_pct == -100%`.
  2. **Sibling sweep:** Audited all `TimerResist` reads and `while self.t >= *_ready` loops in `engine/act.rs` (`basic_ready`, `comp_ready`, `summon_ready`).
  3. **Structural fix design:** Clamp `resist = (1.0 - ...).max(0.0)` in `slow()` and `exec_timer`, clamp `(1.0 + (base + mod_s) / 100.0).max(0.01)` in `basic_cd`, and floor cooldown increments with `.max(1)` ms in `act.rs` (`0` changes across all 379 oracle vectors where `timer_resist <= 30.0`, `basic_speed_pct >= 0.0`).
- **Writable files:** `v2/crates/sim-combat/src/{engine/state_ops.rs,engine/act.rs,effects/actions_core.rs}`
- **Mandatory P1 regression test (`v2/crates/sim-combat/tests/wave15_2b_combat_safety_tests.rs`):** Assert `timer_resist = 250.0` + 3 `Slowed` stacks and `basic_speed_pct = -100.0` terminate cleanly with finite `hp`/`qi` and zero hang/overflow.

#### `RC2B-P1-02` `[PRE-EXISTING]` — Out-of-bounds panic in `LadderData::{rung_profile, rung_profile_arc}` & `eval_panel_with` on empty `rungs`, plus `/ g` `NaN`/`Inf` in `scale_profile_rung` / `build_ladder_data`
- **Merged Raw IDs:** `R8_N05-F-02`, `R8_H05-P3-1`
- **Locations:** `v2/crates/sim-combat/src/{ranking_walk.rs:14-22,41-57,94-95, ranking.rs:319-342}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `0usize.saturating_sub(1) == 0` still panics on empty `Vec`; `eval_panel_with` validated only `ladders` (not `rungs`) after calling `ladder_row`; `scale_profile_rung` divided `block /= g` without checking `g.is_finite() && g > 0.0` (triggered by `build_ladder_data` at `k = ±2200`).
  2. **Sibling sweep:** Checked all indexing on `self.ladders` and `self.rungs` in `ranking_walk.rs` and `ranking.rs`.
  3. **Structural fix design:** Reject `!g.is_finite() || g <= 0.0` in `build_ladder_data`; guard `scale_profile_rung` for non-positive/non-finite `g`; check `job.realm >= ladder.realm_count() || ladder.ladder_row(job.realm).is_empty() || ladder.rungs.get(job.realm).is_none_or(Vec::is_empty)` first in `eval_panel_with`; make `rung_profile` / `rung_profile_arc` fall back to `default_profile_arc()` instead of panicking on empty `rungs`.
- **Writable files:** `v2/crates/sim-combat/src/{ranking_walk.rs,ranking.rs}`
- **Mandatory P1 regression test (`v2/crates/sim-combat/tests/wave15_2b_combat_safety_tests.rs`):** Assert empty `rungs` in `eval_panel_with` & `rung_profile_arc` never panics, and `build_ladder_data` with `k_min = -2200` or `k_max = 2200` returns `Err`.

#### `RC2B-P1-03` `[PRE-EXISTING]` — `eval_panel_with` & `PanelWalkState` corrupt ratings and produce negative fight counts when `probe_fights <= 0` or `coarse_probe_fights <= 0`
- **Merged Raw IDs:** `R8_N05-F-03`
- **Locations:** `v2/crates/sim-combat/src/{ranking_walk.rs:247-259,308-309, ranking.rs:328-354}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** `PanelWalkState::new` clamped `step >= 1` and `bracket_stop >= 1` but left `fights` unclamped (`i32`), so `fights <= 0` executed 0 fights while inverting `won = 0.0 > fights * 0.5`, decrementing persisted `counts`, and feeding negative weights to `solve_base`.
  2. **Sibling sweep:** Checked all `PanelKnobs` consumers in `ranking.rs` and `ranking_walk.rs`.
  3. **Structural fix design:** Clamp `fights: if fights < 1 { 1 } else { fights }` in `PanelWalkState::new` and read `let fights = walk.fights;` inside `eval_panel_with`.
- **Writable files:** `v2/crates/sim-combat/src/{ranking_walk.rs,ranking.rs}`
- **Mandatory P1 regression test (`v2/crates/sim-combat/tests/wave15_2b_combat_safety_tests.rs`):** Assert `probe_fights = -4` and `0` clamp to `1`, run positive fights, never decrement `counts`, and return finite `base`.

#### `RC2B-P1-04` `[PRE-EXISTING]` — `Fight::soul_hit` divides `0.0 / 0.0 = NaN` when `ds_def == 0.0`, turning zero-divine-sense soul strikes into maximum `soul_cap` damage
- **Merged Raw IDs:** `R8_N05-F-04`, `R8_H05-P2-3`
- **Locations:** `v2/crates/sim-combat/src/engine/hit_dot_soul.rs:454-480`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Unvalidated `ds_def == 0.0` produces `rho = 0.0 / 0.0 = NaN` (or `0.0 * +Inf = NaN`), bypassing `rho < rho_min`, and IEEE-754 `f64::NAN.min(soul_cap)` returns `soul_cap`.
  2. **Sibling sweep:** Checked all `divine_sense` / `ts_spent` divisions in `hit_dot_soul.rs` and `effects/read.rs` (`read.rs:261` already guards `foe_ds > 0.0`).
  3. **Structural fix design:** Early-return `0.0` when `!(ds_att > 0.0)`; when `!(ds_def > 0.0)` and `ds_att > 0.0`, avoid `0.0 * +Inf = NaN` by checking `art.base.soul_pct <= 0.0 || supp <= 0.0` -> `0.0`, else `self.k.soul_cap`; guard `!rho.is_finite() || rho < self.k.rho_min` (`0` changes on 379/379 oracle vectors where `divine_sense >= 0.35`).
- **Writable files:** `v2/crates/sim-combat/src/engine/hit_dot_soul.rs`
- **Mandatory P1 regression test (`v2/crates/sim-combat/tests/wave15_2b_combat_safety_tests.rs`):** Assert `(ds_att=0, ds_def=0)` deals `0.0` damage (not `soul_cap`), and `(ds_att>0, ds_def=0, soul_pct=0)` deals `0.0`.

#### `RC2B-P1-05` `[PRE-EXISTING]` — Unvalidated positive denominators across `unpack_constants_json`, `unpack_profile_json`, `compile_sim_build_json`, `defence.rs`, `act_pay.rs`, and `pulse.rs`
- **Merged Raw IDs:** `R8_N05-F-05`, `R8_H05-P2-4`, `R8_H05-P2-5`
- **Locations:** `v2/crates/sim-combat/src/{compiler/constants.rs:208,283-298, compiler/pack_profile.rs:31-39, compiler/sim_build.rs:32-34,84-89, defence.rs:366,377, engine/act_pay.rs:235, engine/pulse.rs:421,430}`
- **Root-Cause Diagnosis:**
  1. **Why it happened:** Wave 14 validated `pulse_ms > 0` in `constants.rs` and `ward_layer > 0` in `sim_build.rs`, leaving `cooldown_min`, `regen_k`, `cost_scale`, `u[*]`, `realm_def[*]`, `pack_profile.{ward_layer,n_body,n_qi}`, and `sim_build.{n_body,n_qi}` (defaulting to `0.0`!) unvalidated.
  2. **Sibling sweep:** Checked all three profile/constant entry points plus hot-path divisions (`defence.rs:366,377`, `act_pay.rs:235`, `pulse.rs:421,430`).
  3. **Structural fix design:** Validate `cooldown_min > 0`, `regen_k > 0`, `cost_scale > 0`, `u[r] > 0`, `realm_def[r] > 0` in `unpack_constants_json`; validate `ward_layer > 0`, `n_body > 0`, `n_qi > 0` in `unpack_profile_json`; default omitted `n_body`/`n_qi` to `1.0` in `compile_sim_build_json` and reject explicit `<= 0.0` / non-finite; add inline `> 0.0` guards in `defence.rs`, `act_pay.rs`, and `pulse.rs` (keep `pulse.rs <= 780` LOC!).
- **Writable files:** `v2/crates/sim-combat/src/{compiler/constants.rs,compiler/pack_profile.rs,compiler/sim_build.rs,defence.rs,engine/act_pay.rs,engine/pulse.rs}`
- **Mandatory P1 regression test (`v2/crates/sim-combat/tests/wave15_2b_combat_safety_tests.rs`):** Assert invalid `cooldown_min=0`, `regen_k=0`, `cost_scale=0`, `u=[0]`, `realm_def=[0]`, packed `ward_layer=0`/`n_body=0`/`n_qi=0`, and explicit `sim_build` `n_body=0` all return `Err`, while minimal `sim_build` omitting `n_body`/`n_qi` defaults to `1.0` and finishes a fight with zero `NaN`.

### P2 Findings (`2B`)

#### `RC2B-P2-01` `[PRE-EXISTING]` — `compile_tribulation_boss` silently degrades non-finite `m_eff` to `1.0` and accepts `m_eff <= 0.0` (plus `dv_i64` float saturation)
- **Merged Raw IDs:** `R8_N05-F-06`, `R8_H05-P3-5` | **Location:** `v2/crates/sim-combat/src/tribulation_rules.rs:116-122, 341-350`
- **Root-Cause Diagnosis:** (1) **Why:** `Value::from(NaN|Inf)` produces `Value::Null`, causing `compile_build_json` to fall back silently to `1.0`, while `m_eff <= 0.0` yields `n_body <= 0.0`; `dv_i64` casts `1e20 as i64` saturating to `i64::MAX`. (2) **Sibling sweep:** Checked all `m_eff` and `dv_i64` uses in `tribulation_rules.rs`. (3) **Fix:** Reject `!m_eff.is_finite() || m_eff <= 0.0` at entry of `compile_tribulation_boss`; bound `dv_i64` float range `f >= i64::MIN as f64 && f < 9_223_372_036_854_775_808.0`.
- **Writable files:** `v2/crates/sim-combat/src/tribulation_rules.rs`

#### `RC2B-P2-02` `[PRE-EXISTING]` — Unguarded dynamic modifier/debuff & pool denominators in combat hot paths
- **Merged Raw IDs:** `R8_N05-F-07`, `R8_H05-P2-6`, `R8_H05-P2-7`
- **Locations:** `v2/crates/sim-combat/src/{engine/hit.rs:91,127,142,549-551, engine/hit_defend.rs:281,293, engine/act_fire.rs:487-489, engine/talismans_pb.rs:487-489, engine/pulse.rs:415-421, engine/init_log.rs:220-235, engine/state_ops.rs:435, effects/read.rs:43-183, effects/actions_core.rs:188, effects/actions_advanced.rs:622}`
- **Root-Cause Diagnosis:** (1) **Why:** Unlike `art_speed` (`state_ops.rs:437`, `.max(0.01)`) and `CompanionSpeed` (`init_log.rs:247`, `.max(0.01)`), `HealTakenDown`, `DampenTaken`, `stag`, `hz`, `opening_haste`, `overheat`, and pool-ratio divides lacked positivity floors. (2) **Sibling sweep:** Exhaustively swept all `/` divisions across `engine/` and `effects/`. (3) **Fix:** Floor `1.0 + dsum(HealTakenDown)`, `1.0 + damp`, `stag`, `hz`, `1.0 + haste / 100.0` at `.max(0.01)`; guard `cooldown_min > 0.0`, `hp_max > 0.0`, `qi_max > 0.0`, `foe_m > 0.0` (`0` changes across all 379/379 oracle vectors).
- **Writable files:** `v2/crates/sim-combat/src/{engine/hit.rs,engine/hit_defend.rs,engine/act_fire.rs,engine/talismans_pb.rs,engine/pulse.rs,engine/init_log.rs,engine/state_ops.rs,effects/read.rs,effects/actions_core.rs,effects/actions_advanced.rs}`

#### `RC2B-P2-03` `[REGRESSION]` — `run_tribulation_arc` sanctuary attenuation fallback assumes `raw_m_eff == 1.0` when `wave_raw_m_eff` is omitted
- **Merged Raw IDs:** `R8_N05-F-08` | **Location:** `v2/crates/sim-combat/src/tribulation.rs:420-448`
- **Root-Cause Diagnosis:** (1) **Why:** Wave 14's fallback passed `raw = 1.0` into `apply_sanctuary_m_eff`, over-scaling multi-wave bosses with `raw_m_eff > 1.0` by +25% vs `tribulation_runner.gd:200-202`. (2) **Sibling sweep:** Verified `sim-session/src/actions/turn_cult_trib.rs` avoids this via `sanctuary_already_applied: true`; direct `run_tribulation` callers hit it. (3) **Fix:** When `wave_raw_m_eff[idx]` is omitted, infer `raw_est = bw.profile.n_body.max(bw.profile.n_qi).max(1e-9)` and scale by `apply_sanctuary_m_eff(raw_est, mult, floor) / raw_est` (matching oracle exactly for unit-base bosses and monotonically respecting `floor`).
- **Writable files:** `v2/crates/sim-combat/src/tribulation.rs`

#### `RC2B-P2-04` `[PRE-EXISTING]` — `compile_build_json` omits strict oracle schema and key validation from `build_compiler.hpp:4514-4745`
- **Merged Raw IDs:** `R8_N05-F-09`, `R8_H05-P3-2` | **Locations:** `v2/crates/sim-combat/src/compiler/{build_compile.rs:435-492, build_helpers.rs:80-160}`
- **Root-Cause Diagnosis:** (1) **Why:** Original port omitted non-object rejection, required `"layers"`/`"arts"` checks, unknown top-level/`ward`/`body` key allowlists, and unknown element errors in `purity` / `stack_alias`. (2) **Sibling sweep:** Confirmed all 23 live bosses in `assets/data/tribulation_bosses.json` and all existing `sim-combat` tests pass strict validation. (3) **Fix:** Enforce `build_compiler.hpp:4514-4745` schema checks (non-object root, required `"layers"` & `"arts"`, allowed top-level/`ward`/`body` keys, valid `purity` & `stack_alias` element names).
- **Writable files:** `v2/crates/sim-combat/src/compiler/{build_compile.rs,build_helpers.rs}`

### P3 Findings (`2B`)

#### `RC2B-P3-01` `[PRE-EXISTING]` — `keep_chance` returns `NaN` for `+Inf`, NaN-safe clamps in `ranking`/`tribulation`, and defensive `.get()` indexing in engine
- **Merged Raw IDs:** `R8_N05-F-10`, `R8_H05-P3-3`, `R8_H05-P3-6`
- **Locations:** `v2/crates/sim-combat/src/{tribulation_settle.rs:21-41, tribulation.rs:92,106, ranking.rs:137-138, engine/act.rs:71, engine/statuses.rs:359,552, engine/clock_helpers.rs:419}`
- **Root-Cause Diagnosis:** (1) **Why:** `+Inf / (+Inf + k) = NaN` turned infinite keep chance into `0%` keep; `mirror_from_fight`/`carry_over_shares` relied on `f64::clamp`/`clamp_f64` which preserve `NaN` (matching Godot `Math::clamp` — do NOT alter `sim_core::gmath::clamp_f64`!); 4 engine sites used unchecked indexing. (2) **Sibling sweep:** Checked all `keep_chance` callers and engine `live_arts`/`order` indexers. (3) **Fix:** Handle `is_nan() => 0.0` and `is_infinite() => 1.0` in `keep_chance`; sanitize non-finite inputs before clamping in `mirror_from_fight` and `carry_over_shares`; use `.get(i)` / `n_order < MAXST` guards at the 4 engine sites.
- **Writable files:** `v2/crates/sim-combat/src/{tribulation_settle.rs,tribulation.rs,ranking.rs,engine/act.rs,engine/statuses.rs,engine/clock_helpers.rs}`

### v1 Test Migration Folded into `2B`
- **v1 Historical Test Migration Clusters (`M08–M09`, `11` v1 suites, all `<= 780` LOC):**
  - **`M08`:** `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` (~640 LOC — 9 v1 suites: AC-TK-68..79 data lint on `tribulation_rules.json` + `tribulation_bosses.json`, 4-wave Lv110 Ascension `wave_slots`, boss draw 1k/10k seed invariants, HP/Qi carryover curve, all 6 wave-ending rulings).
  - **`M09`:** `v2/crates/sim-combat/tests/v1_migrated_compiler_and_telemetry_regressions.rs` (~520 LOC — 2 v1 suites: log-on/off bit-identity, historical BUG-0008..0052 compiler traps, telemetry truth).

---

## 7. Rejected False Positives (`5` Rejected with Exact `file:line` Code Proof)

| Raw ID | Sub-Lane | Claim | Rejection Proof |
|---|---|---|---|
| **`R8_N04-P2-5`** | `2A` | `render_dialogue_bilingual` ignores `req.speaker_sect` and emits `"tán tu"` / `"a rogue cultivator"` for `{sect}`. | **Intentional Wave 14 anti-leak contract (`RC2A-P2-05` / `IC-W14-M2-07`):** Locked by `v2/crates/sim-rules/tests/rules_wave14_tests.rs:661-707` (`bilingual_sect_key_no_leak_and_localized_gd_high_realm`) — `req.speaker_sect` is an internal slug (`"s12"`/`"thien_xu"`), NEVER player-facing text; display names pass via `DialogueExtras.speaker_sect_name` (`sim-story/src/interaction/dialogue_voice.rs:193-199`). |
| **`R8_H05-P2-1`** | `2B` | `raw_expr.rs:624-635` `RemoveArt`/`CopyFoeArt` defaults (`0.30`/`0.7`) diverge from `build_compiler.hpp` (`0.0`/`1.0`). | **Intentional Wave 13 unified-compiler contract (`P3-17`):** Locked by `v2/crates/sim-combat/tests/combat_wave13_tests.rs:554-564` (`raw_expr_remove_art_and_copy_foe_art_defaults_match_packed`), matching `pack_common.hpp:2228-2235`; 100% of live `assets/data/combat_effects.json` entries explicitly set these keys. |
| **`R8_H05-P2-2`** | `2B` | `tribulation.rs:333-336,476-487` flips stock lookup precedence (`art_id` before `template`). | **Intentional Wave 14 per-tier stock contract (`RC2B-P1-03` / `IC-W14-M1-05`):** Locked by `v2/crates/sim-combat/tests/wave14_combat_tests.rs:283-420` (`tribulation_arc_prefers_tier_specific_aid_stock_over_pooled_template_stock`) so `tal:hoa_cau:t4` never cross-decrements bare `hoa_cau`. |
| **`R8_H06-P3-6`** | `1B` | Unknown map keys ignored on `Deserialize` in `WorldDbDe`/`RestOwned`/`SessionLightOwned`, and `decode_world_ttd2` omits `session.version == 3`. | **Intentional TTD2 forward-compatibility & test invariant:** Ignoring unknown fields on minor forward upgrades is deliberate (whereas duplicate keys fail closed in `save_sparse_strict.rs`), and unit-test `SessionState::default()` fixtures legitimately carry `version: 0` (`import_godot_json_save` enforces `version == 3` for v3 imports). |
| **`R8_H06-P3-7`** | `1B` | `transfer_above_floor` / batch helpers return `Ok(0.0)` / `continue` on `NaN`/non-positive amounts. | **Intentional contract locked by unit test:** `sim-state/src/ledger/escrow.rs:384-394` (`detached_player_mutations_and_nan_reserve_floors_fail_closed`) explicitly asserts `transfer_above_floor(..., f64::NAN)` returns `Ok(0.0)`, and `<= 0.0` batch entries are standard no-op rows in `sim-world` seasonal economy ticks. |

---

## 8. 100% Raw-ID Accounting Table (`146 / 146` Reconciled)

| Source Report | Raw ID | Disposition | Target RC / Owner |
|---|---|---|---|
| `R8_H01` | `P3-01` | Verified RC | `RC1A-P3-01` (`1A`) |
| `R8_H01` | `P3-02` | Verified RC | `RC1A-P3-02` (`1A`) |
| `R8_N02` | `R8_N02-P1-01` | Verified RC | `RC1A-P1-01` (`1A`) |
| `R8_N02` | `R8_N02-P1-02` | Verified RC | `RC1A-P1-02` (`1A`) |
| `R8_N02` | `R8_N02-P2-01` | Verified RC | `RC1A-P2-01` (`1A`) |
| `R8_N02` | `R8_N02-P2-02` | Verified RC | `RC1A-P2-02` (`1A`) |
| `R8_N02` | `R8_N02-P2-03` | Verified RC | `RC1A-P2-03` (`1A`) |
| `R8_N02` | `R8_N02-P2-04` | Verified RC | `RC1A-P2-05` (`1A`) |
| `R8_N02` | `R8_N02-P2-05` | Verified RC | `RC1A-P2-06` (`1A`) |
| `R8_N02` | `R8_N02-P3-01` | Verified RC | `RC1A-P3-04` (`1A`) |
| `R8_N02` | `R8_N02-P3-02` | Verified RC | `RC1A-P3-05` (`1A`) |
| `R8_N02` | `R8_N02-P3-03` | Verified RC | `RC1A-P3-06` (`1A`) |
| `R8_H02` | `R8_H02-P2-01` | Dup Merged | `RC1A-P1-01` (`1A`) |
| `R8_H02` | `R8_H02-P2-02` | Verified RC | `RC1A-P2-04` (`1A`) |
| `R8_H02` | `R8_H02-P3-01` | Verified RC | `RC1A-P3-03` (`1A`) |
| `R8_H02` | `R8_H02-P3-02` | Dup Merged | `RC1A-P2-06` (`1A`) |
| `R8_H02` | `R8_H02-P3-03` | Dup Merged | `RC1A-P2-05` (`1A`) |
| `R8_H02` | `R8_H02-P3-04` | Dup Merged | `RC1A-P2-05` (`1A`) |
| `R8_H02` | `R8_H02-P3-05` | Dup Merged | `RC1A-P2-04` (`1A`) |
| `R8_H02` | `R8_H02-P3-06` | Dup Merged | `RC1A-P3-04` (`1A`) |
| `R8_C04` | `C04-14` | Accepted In -> Verified RC | `RC1A-P3-07` (`1A`, `#297`/`#299`) |
| `R8_N06` | `R8_N06-P1-01` | Verified RC | `RC1B-P1-01` (`1B`) |
| `R8_N06` | `R8_N06-P1-02` | Verified RC | `RC1B-P1-02` (`1B`) |
| `R8_N06` | `R8_N06-P1-03` | Verified RC | `RC1B-P1-03` (`1B`) |
| `R8_N06` | `R8_N06-P1-04` | Verified RC | `RC1B-P1-04` (`1B`) |
| `R8_N06` | `R8_N06-P2-01` | Verified RC | `RC1B-P2-01` (`1B`) |
| `R8_N06` | `R8_N06-P2-02` | Verified RC | `RC1B-P2-02` (`1B`) |
| `R8_N06` | `R8_N06-P2-03` | Verified RC | `RC1B-P2-03` (`1B`) |
| `R8_N06` | `R8_N06-P3-01` | Dup Merged | `RC1B-P2-03` (`1B`) |
| `R8_N06` | `R8_N06-P3-02` | Verified RC | `RC1B-P3-01` (`1B`) |
| `R8_H06` | `P1-1` | Dup Merged | `RC1B-P1-02` (`1B`) |
| `R8_H06` | `P1-2` | Dup Merged | `RC1B-P1-02` (`1B`) |
| `R8_H06` | `P2-1` | Dup Merged | `RC1B-P1-04` (`1B`) |
| `R8_H06` | `P2-2` | Dup Merged | `RC1B-P2-01` (`1B`) |
| `R8_H06` | `P2-3` | Verified RC | `RC1B-P2-04` (`1B`) |
| `R8_H06` | `P2-4` | Dup Merged | `RC1B-P2-03` (`1B`) |
| `R8_H06` | `P2-5` | Verified RC | `RC1B-P2-05` (`1B`) |
| `R8_H06` | `P3-1` | Dup Merged | `RC1B-P1-03` (`1B`) |
| `R8_H06` | `P3-2` | Dup Merged | `RC1B-P1-01` (`1B`) |
| `R8_H06` | `P3-3` | Dup Merged | `RC1B-P2-02` (`1B`) |
| `R8_H06` | `P3-4` | Verified RC | `RC1B-P3-02` (`1B`) |
| `R8_H06` | `P3-5` | Verified RC | `RC1B-P3-03` (`1B`) |
| `R8_H06` | `P3-6` | Rejected FP | Intentional forward-compat (§7) |
| `R8_H06` | `P3-7` | Rejected FP | Locked by `escrow.rs:384` (§7) |
| `R8_C03` | `C03-P3-3` | Accepted In -> Dup Merged | `RC1B-P2-01` (`1B`, `#295`/`#296`) |
| `R8_N03` | `R8_N03-P2-01` | Verified RC | `RC2A-P2-01` (`2A`) |
| `R8_N03` | `R8_N03-P3-01` | Verified RC | `RC2A-P3-01` (`2A`) |
| `R8_N03` | `R8_N03-P3-02` | Dup Merged | `RC2A-P2-01` (`2A`) |
| `R8_N03` | `R8_N03-P3-03` | Verified RC | `RC2A-P3-02` (`2A`) |
| `R8_N03` | `R8_N03-P3-04` | Verified RC | `RC2A-P3-03` (`2A`) |
| `R8_N03` | `R8_N03-P3-05` | Dup Merged | `RC2A-P3-03` (`2A`) |
| `R8_H03` | `P2-01` | Verified RC | `RC2A-P2-02` (`2A`) |
| `R8_H03` | `P2-02` | Verified RC | `RC2A-P2-03` (`2A`) |
| `R8_H03` | `P3-01` | Verified RC | `RC2A-P3-04` (`2A`) |
| `R8_H03` | `P3-02` | Dup Merged | `RC2A-P3-01` (`2A`) |
| `R8_H03` | `P3-03` | Dup Merged | `RC2A-P2-01` (`2A`) |
| `R8_H03` | `P3-04` | Dup Merged | `RC2A-P2-01` (`2A`) |
| `R8_H03` | `P3-05` | Dup Merged | `RC2A-P3-04` (`2A`) |
| `R8_H03` | `P3-06` | Dup Merged | `RC2A-P3-04` (`2A`) |
| `R8_H03` | `P3-07` | Verified RC | `RC2A-P3-05` (`2A`) |
| `R8_H03` | `P3-08` | Dup Merged | `RC2A-P3-05` (`2A`) |
| `R8_H03` | `P3-09` | Dup Merged | `RC2A-P3-05` (`2A`) |
| `R8_H03` | `P3-10` | Dup Merged | `RC2A-P3-03` (`2A`) |
| `R8_H03` | `P3-11` | Dup Merged | `RC2A-P3-05` (`2A`) |
| `R8_H03` | `P3-12` | Dup Merged | `RC2A-P3-05` (`2A`) |
| `R8_N04` | `P1-1` | Verified RC | `RC2A-P1-01` (`2A`) |
| `R8_N04` | `P1-2` | Verified RC | `RC2A-P1-02` (`2A`) |
| `R8_N04` | `P1-3` | Verified RC | `RC2A-P1-03` (`2A`) |
| `R8_N04` | `P2-1` | Verified RC | `RC2A-P2-04` (`2A`) |
| `R8_N04` | `P2-2` | Verified RC | `RC2A-P2-05` (`2A`) |
| `R8_N04` | `P2-3` | Verified RC | `RC2A-P2-06` (`2A`) |
| `R8_N04` | `P2-4` | Verified RC | `RC2A-P2-07` (`2A`) |
| `R8_N04` | `P2-5` | Rejected FP | Locked by `rules_wave14_tests.rs:661` (§7) |
| `R8_N04` | `P2-6` | Verified RC | `RC2A-P2-08` (`2A`) |
| `R8_N04` | `P3-1` | Verified RC | `RC2A-P3-06` (`2A`) |
| `R8_N04` | `P3-2` | Verified RC | `RC2A-P3-07` (`2A`) |
| `R8_N04` | `P3-3` | Verified RC | `RC2A-P3-08` (`2A`) |
| `R8_N04` | `P3-4` | Verified RC | `RC2A-P3-09` (`2A`) |
| `R8_N04` | `P3-5` | Dup Merged | `RC2A-P3-08` (`2A`) |
| `R8_H04` | `P2-01` | Dup Merged | `RC2A-P1-01` (`2A`) |
| `R8_H04` | `P2-02` | Dup Merged | `RC2A-P2-08` (`2A`) |
| `R8_H04` | `P2-03` | Dup Merged | `RC2A-P2-05` (`2A`) |
| `R8_H04` | `P3-01` | Dup Merged | `RC2A-P1-01` (`2A`) |
| `R8_H04` | `P3-02` | Dup Merged | `RC2A-P2-08` (`2A`) |
| `R8_H04` | `P3-03` | Dup Merged | `RC2A-P3-06` (`2A`) |
| `R8_H04` | `P3-04` | Dup Merged | `RC2A-P2-04` (`2A`) |
| `R8_H04` | `P3-05` | Dup Merged | `RC2A-P3-07` (`2A`) |
| `R8_H04` | `P3-06` | Dup Merged | `RC2A-P1-03` (`2A`) |
| `R8_H04` | `P3-07` | Dup Merged | `RC2A-P3-07` (`2A`) |
| `R8_H04` | `P3-08` | Dup Merged | `RC2A-P3-08` (`2A`) |
| `R8_N05` | `F-01` | Verified RC | `RC2B-P1-01` (`2B`) |
| `R8_N05` | `F-02` | Verified RC | `RC2B-P1-02` (`2B`) |
| `R8_N05` | `F-03` | Verified RC | `RC2B-P1-03` (`2B`) |
| `R8_N05` | `F-04` | Verified RC | `RC2B-P1-04` (`2B`) |
| `R8_N05` | `F-05` | Verified RC | `RC2B-P1-05` (`2B`) |
| `R8_N05` | `F-06` | Verified RC | `RC2B-P2-01` (`2B`) |
| `R8_N05` | `F-07` | Verified RC | `RC2B-P2-02` (`2B`) |
| `R8_N05` | `F-08` | Verified RC | `RC2B-P2-03` (`2B`) |
| `R8_N05` | `F-09` | Verified RC | `RC2B-P2-04` (`2B`) |
| `R8_N05` | `F-10` | Verified RC | `RC2B-P3-01` (`2B`) |
| `R8_H05` | `P2-1` | Rejected FP | Locked by `combat_wave13_tests.rs:554` (§7) |
| `R8_H05` | `P2-2` | Rejected FP | Locked by `wave14_combat_tests.rs:283` (§7) |
| `R8_H05` | `P2-3` | Dup Merged | `RC2B-P1-04` (`2B`) |
| `R8_H05` | `P2-4` | Dup Merged | `RC2B-P1-05` (`2B`) |
| `R8_H05` | `P2-5` | Dup Merged | `RC2B-P1-05` (`2B`) |
| `R8_H05` | `P2-6` | Dup Merged | `RC2B-P2-02` (`2B`) |
| `R8_H05` | `P2-7` | Dup Merged | `RC2B-P2-02` (`2B`) |
| `R8_H05` | `P3-1` | Dup Merged | `RC2B-P1-02` (`2B`) |
| `R8_H05` | `P3-2` | Dup Merged | `RC2B-P2-04` (`2B`) |
| `R8_H05` | `P3-3` | Dup Merged | `RC2B-P3-01` (`2B`) |
| `R8_H05` | `P3-4` | Dup Merged | `RC2B-P1-01` (`2B`) |
| `R8_H05` | `P3-5` | Dup Merged | `RC2B-P2-01` (`2B`) |
| `R8_H05` | `P3-6` | Dup Merged | `RC2B-P3-01` (`2B`) |
| `R8_C02` | `P1-01..P1-07`, `P2-01..P2-19`, `P3-01..P3-07` (`33` IDs) | Routed Out (ACKed `#297`) | M3 `5A/5B/5C` (M1 supplies `IC-W15-M1-C02A/B/C`) |

---

## 9. Exact Disjoint Writable File Manifest (`1A`, `1B`, `2A`, `2B` — `0` Internal Overlaps)

### Sub-Lane `1A` (Stage S0)
- `v2/crates/sim-core/src/breakdown.rs`
- `v2/crates/sim-api/src/{command.rs,settings.rs,view_character.rs,view_craft_abode.rs,view_world.rs,view_story.rs,lib.rs,view_w14_tests.rs}`
- `v2/crates/sim-api/tests/wave15_1a_api_tests.rs` *(new)*
- `v2/crates/sim-core/bindings/**`, `v2/crates/sim-api/bindings/**`, `v2/packages/bridge-types/src/index.ts`, `v2/packages/bridge-types/src/generated/**`, `v2/packages/bridge-types/dist/**` *(regenerated)*
- `v2/crates/sim-data/src/{lib.rs,stem_shapes.rs,loader.rs,loader_fs.rs,shard.rs,l10n.rs,registry.rs,defs.rs,defs_story.rs,ingest_story.rs,ingest_dao.rs,ingest_dao_pack.rs,ingest_world.rs,ingest_combat.rs,ingest_social.rs,ingest_meta.rs,registry_ingest.rs,load_checks.rs}`
- `v2/crates/sim-data/tests/wave15_1a_data_contracts.rs` *(new)*
- `v2/crates/sim-data/tests/v1_migrated_items_and_crafting_lint.rs` *(new — `M01`)*
- `v2/crates/sim-data/tests/v1_migrated_l10n_and_provenance_lint.rs` *(new — `M02`)*
- `v2/crates/sim-data/tests/v1_migrated_world_and_geo_lint.rs` *(new — `M03`)*

### Sub-Lane `1B` (Stage S0)
- `v2/crates/sim-state/src/{session_state.rs,import_keys.rs,import_json.rs,import_tables.rs,import_tables_v1_compat.rs,hydrate_godot/person.rs}`
- `v2/crates/sim-state/src/ledger/{checked_math.rs,mod.rs,migrate.rs,escrow.rs,batch.rs}`
- `v2/crates/sim-session/src/{save_sparse_strict.rs,save_sparse_session.rs,save_sparse_world.rs,save_world.rs}`
- `v2/crates/sim-session/tests/adversarial_fuzz.rs` *(exclusive `1B` owner per `#297`)*
- `v2/crates/sim-session/tests/wave15_1b_save_codec_tests.rs` *(new)*
- `v2/crates/sim-state/tests/wave15_1b_ledger_and_import_tests.rs` *(new)*
- `v2/crates/sim-state/tests/v1_migrated_world_db_property_and_compaction.rs` *(new — `M21`)*

### Sub-Lane `2A` (Stage S1a)
- `v2/crates/sim-rules/src/character/{linh_can.rs,rules.rs,stat_sheet.rs,stat_sheet_meta.rs,stat_sheet_phases.rs,traits.rs}`
- `v2/crates/sim-rules/src/cultivation/{attempt.rs,cong_phap.rs,cong_phap_progress.rs,mod.rs}`
- `v2/crates/sim-rules/src/dao/{mastery.rs,allocator.rs}`
- `v2/crates/sim-rules/src/items/slots.rs`
- `v2/crates/sim-rules/src/crafting/{herbs.rs,refinery.rs,talismans.rs,talismans_sealable.rs}`
- `v2/crates/sim-rules/src/text/{bilingual.rs,bilingual_address.rs,bilingual_overlay.rs,tier2.rs,prose.rs,prose_tables.rs,prose_overlay.rs,prose_core_select.rs}`
- `v2/crates/sim-rules/tests/rules_wave14_tests.rs` *(doc comment `330 -> 308`)*
- `v2/crates/sim-rules/tests/wave15_2a_rules_regressions.rs` *(new)*
- `v2/crates/sim-rules/tests/v1_migrated_dao_graph_and_effects_lint.rs` *(new — `M04`)*
- `v2/crates/sim-rules/tests/v1_migrated_linh_can_and_cultivation_rules.rs` *(new — `M05`)*
- `v2/crates/sim-rules/tests/v1_migrated_crafting_and_formula_j.rs` *(new — `M06`)*
- `v2/crates/sim-rules/tests/v1_migrated_prose_and_dialogue_lint.rs` *(new — `M07`)*

### Sub-Lane `2B` (Stage S1a)
- `v2/crates/sim-combat/src/{defence.rs,ranking.rs,ranking_walk.rs,tribulation.rs,tribulation_rules.rs,tribulation_settle.rs}`
- `v2/crates/sim-combat/src/engine/{state_ops.rs,act.rs,act_pay.rs,act_fire.rs,hit.rs,hit_defend.rs,hit_dot_soul.rs,init_log.rs,pulse.rs,statuses.rs,talismans_pb.rs,clock_helpers.rs}`
- `v2/crates/sim-combat/src/effects/{read.rs,actions_core.rs,actions_advanced.rs}`
- `v2/crates/sim-combat/src/compiler/{constants.rs,pack_profile.rs,sim_build.rs,build_compile.rs,build_helpers.rs}`
- `v2/crates/sim-combat/tests/wave15_2b_combat_safety_tests.rs` *(new)*
- `v2/crates/sim-combat/tests/v1_migrated_tribulation_lint_and_ascension.rs` *(new — `M08`)*
- `v2/crates/sim-combat/tests/v1_migrated_compiler_and_telemetry_regressions.rs` *(new — `M09`)*
