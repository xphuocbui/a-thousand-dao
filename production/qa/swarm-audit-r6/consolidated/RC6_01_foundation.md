# RC6_01: Consolidated Root-Cause Plan — Foundation Crates (Post-Wave 12)
RAW_INPUT: P0=5 P1=37 P2=38 P3=22
ROOT_CAUSES: P0=1 P1=12 P2=21 P3=16 FALSE_POSITIVES=2 DUPLICATES_MERGED=31

## Scope, Audit Accounting & Execution Guardrails

- **Crates & packages owned:** `v2/crates/sim-core/**`, `v2/crates/sim-api/**`, `v2/crates/sim-data/**`, `v2/packages/bridge-types/**`, `v2/crates/sim-state/**`, `v2/crates/sim-session/src/save_sparse*.rs`, and `v2/crates/sim-session/src/save_world.rs`.
- **v1 Oracle & Live Fixtures Verified (Read-Only):** `C:/Users/xphuo/IdeaProjects/my-game-oracle/src/` (`gameplay/session/game_session.gd`, `gameplay/world/world_db.gd`, `gameplay/game_data.gd`, `gameplay/economy/money_ledger.gd`, `gameplay/economy/market_auctions_clearing.gd`, `gameplay/economy/market_auctions_pool.gd`, `gameplay/combat/ranking/rating_service.gd`), live `assets/data/*.json` (`ui_windows.json`, `dynamic_ages.json`, `combat_library.json`, `world_continent.json`, 236 JSON files scanned), and `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json`.
- **Sources Interrogated (9 reports, 102 raw findings — 100% accounted for):**
  - **Primary reports (all 80 findings):** `R6_N01` (`P0=1 P1=8 P2=5 P3=2` = 16), `R6_H01` (`P0=0 P1=4 P2=7 P3=5` = 16), `R6_N02` (`P0=0 P1=3 P2=3 P3=2` = 8), `R6_H02` (`P0=0 P1=4 P2=7 P3=6` = 17), `R6_N06` (`P0=0 P1=5 P2=4 P3=1` = 10), `R6_H06` (`P0=0 P1=3 P2=6 P3=4` = 13).
  - **Cross-cutting foundation slices (22 findings):** `R6_X02` (`P1-09` = 1), `R6_X03` (`X03-10`, `X03-16`, `X03-19` = 3), `R6_X04` (`P0-01`, `P0-03`, `P0-04`, `P0-05`, `P1-03`, `P1-04`, `P1-05`, `P1-06`, `P1-07`, `P1-08`, `P1-12`, `P2-01`, `P2-02`, `P2-03`, `P2-04`, `P2-05`, `P3-01`, `P3-02` = 18).
- **Accounting Conservation Check (`100%` of 102 raw findings):**
  - **Verified Foundation Root Causes (`RC601-*`):** **50** (`P0=1, P1=12, P2=21, P3=16`) — **32** in Sub-Lane `1A` (`P0=1, P1=7, P2=13, P3=11`), **18** in Sub-Lane `1B` (`P0=0, P1=5, P2=8, P3=5`).
  - **Cross-Crate Handoffs (`HO601-01..HO601-19`):** **19** (`P0=1, P1=10, P2=6, P3=2`; covers 32 raw findings with 13 cross-report duplicates merged).
  - **Rejected False Positives (`RC601-FP-01..02`):** **2** (`P2=1, P3=1`; plus 4 rejected sub-claims documented inline).
  - **Duplicates Merged:** **31** (`18` merged into `RC601-*` + `13` merged into `HO601-*`).
  - **Conservation Check:** `50 + 19 + 2 + 31 = 102 == 102` (0 dropped, 0 double-counted).

### Exact `[REGRESSION]` vs `[PRE-EXISTING]` Split (Baseline: `HEAD` `7e97463e8`, Wave 8 Checkpoint)

| Severity | Foundation RCs (`RC601-*`) | `[REGRESSION]` | `[PRE-EXISTING]` | Sub-Lane `1A` | Sub-Lane `1B` | Handoffs (`HO601-*`) | Handoff `[REG]` / `[PRE]` |
|---|---:|---:|---:|---:|---:|---:|---:|
| **P0** | 1 | 0 | 1 | 1 | 0 | 1 | 1 / 0 |
| **P1** | 12 | 8 | 4 | 7 | 5 | 10 | 7 / 3 |
| **P2** | 21 | 6 | 15 | 13 | 8 | 6 | 3 / 3 |
| **P3** | 16 | 3 | 13 | 11 | 5 | 2 | 0 / 2 |
| **Total** | **50** | **17** | **33** | **32** | **18** | **19** | **11 / 8** |

- **Write-Lock Guardrails (`v2/tools/v2_check.py:73-85`):**
  - Strictly DO NOT modify `v2/Cargo.toml`, `v2/crates/*/Cargo.toml`, `v2/clippy.toml`, `v2/eslint.config.mjs`, `v2/tools/v2_check*.py`, or `v2/tests/sim-oracle-tests/**`.
  - Every `1A` and `1B` fix spec below requires **0 locked-file edits**.
- **Wire Hygiene Rules (`v2/crates/sim-api/src/lib.rs:1-8`):**
  - Zero `serde_json::Value` escape hatches, zero bare `u64`/`i64`/`usize`/`isize` fields (`0 bigint` in TS; use `f64`/`i32`/`u32`/`u8`/`U64Str`), zero top-level `kind` fields on `*View` structs wrapped inside `Reply`, and `#[serde(default)]` on every newly appended DTO field.
  - After `1A` DTO edits land, run `cargo test -p sim-api -p sim-core --lib export_bindings`, run the NodeNext `.js` import rewriter (`RC601-P3-01`), and run `pnpm --dir v2 --filter @ttd/bridge-types build`.

---

## Wave 13 Disjoint Sub-Lane Allocation & Tight-LOC Split Watchlist (`<= 780` Rust / `<= 600` Non-Gen TS)

- **Sub-Lane `1A` (`32` RCs — Pure Foundation Core / Wire / Static Data / Bridge Types):**
  - Owns: `v2/crates/sim-core/**`, `v2/crates/sim-api/src/**`, `v2/crates/sim-data/{src,tests}/**`, `v2/packages/bridge-types/{package.json,scripts/**,src/**,dist/**}`.
- **Sub-Lane `1B` (`18` RCs — World State / Ledger / Importer / TTD2 Persistence):**
  - Owns: `v2/crates/sim-state/{src,tests}/**`, `v2/crates/sim-session/src/save_sparse*.rs`, `v2/crates/sim-session/src/save_world.rs`.
- **Shared files between `1A` and `1B`:** **0 files (100% disjoint)**. Note: `v2/crates/sim-session/src/save.rs` (`SaveMeta`) is owned by `RC6_05` (`sim-session`), NOT `1B`; `1B` only updates the two `SaveMeta` test literals inside `save_world.rs:303,348` once `RC6_05` lands `SaveMeta.year` via the Swarm board.

| File | Sub-Lane | Current LOC | Headroom (`780`/`600`) | Mandatory Pre-Edit Split / LOC Guard |
|---|---|---:|---:|---|
| `v2/crates/sim-data/tests/full_85_stems_parity.rs` | `1A` | **760** | 20 | **DO NOT APPEND.** Place all new `sim-data` negative tests in `loader_and_validation_negatives.rs` (449 LOC) and new `tests/records_wire_roundtrip.rs`. |
| `v2/crates/sim-state/src/world_db/mod.rs` | `1B` | **747** | 33 | **SPLIT FIRST:** Put `verify_non_table_map_ids` (`RC601-P2-16`) in `world_db/audit.rs` (265 LOC) and `places_tile_epoch` setter hook (`RC601-P2-19`) in `world_db/setters.rs` (438 LOC); `mod.rs` gains `<= 15` LOC (~762 LOC). |
| `v2/crates/sim-state/src/ledger/mod.rs` | `1B` | **745** | 35 | **SPLIT FIRST:** Extract `checked_f64_add`, `MAX_EXACT_WHOLE_STONES`, and whole-stone player rounding (`RC601-P1-10`) into new `v2/crates/sim-state/src/ledger/checked_math.rs` (~70 LOC) so `ledger/mod.rs` stays `<= 760` LOC. |
| `v2/crates/sim-data/src/loader.rs` | `1A` | **727** | 53 | **SPLIT FIRST:** Extract `FsAssetSource` directory-scanning / symlink helpers (`RC601-P1-03`, `RC601-P2-10`, `RC601-P3-11`) into new `v2/crates/sim-data/src/loader_fs.rs` (~280 LOC), dropping `loader.rs` to ~460 LOC. |
| `v2/crates/sim-core/tests/primitives_oracle.rs` | `1A` | **714** | 66 | Do not add new tests here; put `Breakdown` wire-sanitizer tests inside `src/breakdown.rs` (415 LOC). |
| `v2/crates/sim-api/src/command.rs` | `1A` | **701** | 79 | `RC601-P3-02` adds `+2` attribute lines (`703` LOC). Safe without split. |
| `v2/crates/sim-state/src/import_keys.rs` | `1B` | **685** | 95 | `RC601-P2-14` + `RC601-P2-17` add ~45 LOC (~730 LOC). If exceeding 740, extract `RATING_*_KEYS` to `import_keys_session.rs`. |
| `v2/crates/sim-data/src/ingest_world.rs` | `1A` | **683** | 97 | `RC601-P3-10` edits types in place (`+0` LOC). |
| `v2/crates/sim-data/src/ingest_dao.rs` | `1A` | **680** | 100 | `RC601-P2-07` adds ~55 LOC (~735 LOC). Keep helpers concise; if >750, extract `parse_dao_mods_pack` to `ingest_dao_pack.rs`. |
| `v2/crates/sim-state/tests/import_and_ledger.rs` | `1B` | **673** | 107 | **SPLIT NEW TESTS:** Create new `v2/crates/sim-state/tests/ledger_hardening.rs` for `RC601-P1-09`..`P1-12` and `P2` regression tests instead of pushing `import_and_ledger.rs` past 780. |
| `v2/crates/sim-session/src/save_sparse_world.rs` | `1B` | **671** | 109 | `RC601-P3-16` adds ~12 LOC (~683 LOC). Safe. |
| `v2/crates/sim-state/src/import_tables.rs` | `1B` | **661** | 119 | `RC601-P1-09` + `P1-11` + `P1-12` + `P2-14` + `P3-12` add ~65 LOC (~726 LOC). Safe. |
| `v2/crates/sim-state/src/world_db/indices.rs` | `1B` | **643** | 137 | `RC601-P2-21` adds ~25 LOC (~668 LOC). Safe. |
| `v2/crates/sim-api/src/view.rs` | `1A` | **643** | 137 | `RC601-P2-02` + `P3-02` add ~25 LOC (~668 LOC). Tests live in `view_tests.rs` (178 LOC). |
| `v2/crates/sim-data/src/load_checks.rs` | `1A` | **434** | 346 | `RC601-P2-06` + `P2-08` + `P2-09` add ~140 LOC (~575 LOC). Safe; split `load_checks_social.rs` only if >700. |
| `v2/crates/sim-api/src/view_craft_abode.rs` | `1A` | **490** | 290 | `RC601-P1-05` + `P2-01` + `P3-03` add ~45 LOC (~535 LOC). Safe. |
| `v2/crates/sim-session/src/save_world.rs` | `1B` | **408** | 372 | `RC601-P1-08` adds ~140 LOC (`check_hot_tables_finiteness` + tests -> ~550 LOC). Safe. |
| `v2/packages/bridge-types/src/{index.ts,client.ts}` | `1A` | **162 / 87** | 438 / 513 | Well under `600` LOC non-gen TS cap. (`src/generated/*.ts` are auto-generated and exempt.) |

---

## Cross-Worker Swarm Interface Contract Table (Zero-Stubbing Board Spec)

All Wave 13 workers (`1A`, `1B`, `sim-rules`/`RC6_02`, `sim-story`/`RC6_04`, `sim-session`/`RC6_05`, `desktop`/`RC6_06`, `web`/`RC6_08`) MUST program directly against these exact Rust/TS wire signatures.

### Part A — New/Modified Foundation Contracts Landed by Wave 13

| Contract ID | Producer Lane & File | Exact Rust / Wire Shape | Downstream Consumers (Zero-Stub Wiring) |
|---|---|---|---|
| **C-01** (`RC601-P1-01`) | `1A`: `v2/crates/sim-data/src/records_entities.rs:366-395` | `PersonRecord` terminal field order frozen to match `save_sparse_people.rs:190-199`: slot `167`: `#[serde(default)] pub extras: OrdMap<String, Value>`, slots `168..=176`: `gp_access_toggles`, `bonus_mastery_points`, `avatar_way_id`, `prep_choice_presets`, `stored_jade_art`, `si_chosen_tag`, `former_sect_id`, `milestone_founded_clan`, `signature_forged_item_name`. Remove `skip_serializing_if` from slots `167..=175` (allow `skip_serializing_if = "Option::is_none"` only on slot `176` or none). | `1B` (`save_sparse_people.rs`, `save_world.rs` tag-2 decode); all crates referencing `PersonRecord` by field name (zero source breakage). |
| **C-02** (`RC601-P0-01`) | `1A`: `v2/crates/sim-api/src/view_lifecycle.rs:301-352` (`PendingModalPayload` inside `PendingModalView`) | Append 2 tagged variants (`#[serde(tag = "kind", rename_all = "snake_case")]`):<br>`WayGlimpse { offers: Vec<DaoWayOfferDto> }` (imports `crate::view_dao::DaoWayOfferDto`),<br>`TribulationReward { target_realm_index: i32, rewards: Vec<TribulationRewardDto> }` (reuses `TribulationRewardDto`). | `RC6_05`: `sim-session/src/views/lifecycle.rs:677-686` emits `WayGlimpse` when `!session.pending_way_glimpse` is empty (reading `"offers"` OR legacy `"offer"`) and `TribulationReward` when `!session.pending_tribulation_reward` is empty.<br>`RC6_08`: `hud_overlays_helpers.ts:51-117`, `TurnControls.tsx:251`, `DaoDoScreen.tsx`, `WayPanel.tsx` render blocking alerts + direct jump-to-resolution. |
| **C-03** (`RC601-P1-04`) | `1A`: `v2/crates/sim-api/src/view_story.rs:86-118` (`TieRowDto`) | Append `#[serde(default)] pub debt_strength: f64` (`0.0..=100.0`, dimensionless favour/debt strength). Narrow `pub debt_lt: f64` doc to actual LT currency debt (`0.0` when absent). | `RC6_05`: `sim-session/src/views/story.rs:624-649` sets `debt_strength: (sim_world::ties::debt_s(&tcfg, tie, abs_season) as f64) / 100.0` (`0.0..=100.0`) and `debt_lt` strictly from `tie.debt["amount_lt" \| "lt"]` (default `0.0`).<br>`RC6_08`: remove `debt_strength?: number` from `ExtendedTieRowDto` in `TieCard.tsx:31`. |
| **C-04** (`RC601-P1-05`) | `1A`: `v2/crates/sim-api/src/view_craft_abode.rs:237-265` (`TalismanItemDto`) | Append:<br>`#[serde(default)] pub slotted: bool`,<br>`#[serde(default)] pub slot_index: Option<u32>`,<br>`#[serde(default)] pub reserved: bool`. | `RC6_05`: `sim-session/src/views/craft_abode_workshop.rs:504-525` derives `slotted`/`slot_index` from `person.slotted_talismans` & `person.slotted_phu_bao`, `reserved: it.reserved.unwrap_or(false)`; `actions/refining.rs:148-167` handles `"unslot_talisman"` clearing both pouches.<br>`RC6_08`: delete `slot_index`/`combat_slot`/`slotted`/`reserved` shims in `TalismanArsenalTab.tsx:31-38`. |
| **C-05** (`RC601-P1-06`) | `1A`: `v2/crates/sim-api/src/view_character.rs:181-225` (`ItemCardDto`) | Append `#[serde(default)] pub sealed: bool`. | `RC6_05`: `sim-session/src/views/character_inventory.rs:184-210` sets `sealed` via shared predicate matching `actions/turn_cult_treasures.rs`.<br>`RC6_08`: remove cast in `inventory_helpers.ts:196-199`. |
| **C-06** (`RC601-P1-07`) | `1A`: `v2/crates/sim-api/src/view_world.rs:45-56` (`SectWarDto`) | Append `#[serde(default)] pub is_vassal: bool`. | `RC6_05`: `sim-session/src/views/world.rs:103-165` populates `is_vassal: vs.lord_id.as_deref() == Some(sect.id.as_str())` and includes vassal sects even if absent from `sect.relation`.<br>`RC6_08`: remove cast in `SectActionDialogs.tsx:87,152-153`. |
| **C-07** (`RC601-P2-01`) | `1A`: `v2/crates/sim-api/src/view_craft_abode.rs:55-84` (`AbodeDetailView`) | Change `price_mult` to `#[serde(default = "default_price_mult")]` (`1.0`); append:<br>`#[serde(default)] pub is_rented: bool`,<br>`#[serde(default)] pub can_leave_abode: bool`. | `RC6_05`: `sim-session/src/views/craft_abode.rs:31,42,53,355` populates `is_rented` (already computed at line `344`) and `can_leave_abode` (true when holding a leaveable abode/residence); `actions/abode_beasts.rs:51-65` handles `"leave_abode"`.<br>`RC6_08`: remove `AbodeDetailViewExt` in `AbodeHeaderActions.tsx:25-30`. |
| **C-08** (`RC601-P2-02`) | `1A`: `v2/crates/sim-api/src/view.rs:238-285` (`WorldSummaryView`) | Append:<br>`#[serde(default)] pub playthrough_status: String`,<br>`#[serde(default)] pub biome: Option<String>`,<br>`#[serde(default)] pub region_name: Option<String>`,<br>`#[serde(default)] pub climate_band: Option<String>`,<br>`#[serde(default)] pub temp_c: Option<f64>`. *(Do NOT add `at_war` — `player_at_war: bool` already exists at `view.rs:274`!)* | `RC6_05`: `sim-session/src/host_dispatch.rs:33` populates `playthrough_status: self.session.playthrough_status.clone()` plus player's current place/region `biome`, `region_name`, `climate_band`, `temp_c`.<br>`RC6_08`: drop casts in `GameMenuOverlay.tsx:350`, `TopHudBar.tsx:169-174`, `use_shell_media.ts:27-35` (use `player_at_war`, delete `at_war`). |
| **C-09** (`RC601-P2-03`) | `1A`: `v2/crates/sim-api/src/view_observer_god.rs:175-215` (`ObserverDashboardView` + new `ObserverWatchlistItemDto`), exported in `sim-api/src/lib.rs` & `bridge-types/src/index.ts` | New `#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)] #[ts(export)] pub struct ObserverWatchlistItemDto { pub id: String, pub name: String, pub subtitle: String, pub star_level: u8 }`. Append to `ObserverDashboardView`:<br>`#[serde(default)] pub sandbox_enabled: bool`,<br>`#[serde(default)] pub milestones: Vec<String>`,<br>`#[serde(default)] pub arcs: Vec<ObserverWatchlistItemDto>`,<br>`#[serde(default)] pub memorials: Vec<ObserverWatchlistItemDto>`. | `RC6_05`: `sim-session/src/views/observer_god.rs:323,409` populates `sandbox_enabled`, unlocked `milestones` from `w_observer_state`, active watched `arcs`, and fallen `memorials`.<br>`RC6_08`: remove casts in `HudOverlaysMount.tsx:292-296,412-413` (map `star_level === 2 ? 2 : 1`) and `ObserverJournalOverlay.tsx:152`. |
| **C-10** (`RC601-P2-04`) | `1A`: `v2/crates/sim-api/src/view_lifecycle.rs:139-172` (`SuccessionDetailView`) | Append `#[serde(default)] pub playthrough_mode: String`. | `RC6_05`: `sim-session/src/views/lifecycle.rs:306,318,365` sets `playthrough_mode: session.playthrough_mode.clone()` and enforces `p.level >= level_cap(d)` on `can_retire_peacefully`.<br>`RC6_08`: remove `playthrough_mode?: string` cast in `succession/route.tsx:71`. |
| **C-11** (`RC601-P3-03`) | `1A`: `v2/crates/sim-api/src/view_craft_abode.rs:456-490` (`PlaceDetailView` + new `PlaceResidentSummaryDto`), `view_story.rs:11-35` (`QuestSummaryDto`), `sim-api/src/lib.rs`, `bridge-types/src/index.ts` | New `pub struct PlaceResidentSummaryDto { pub person_id: String, pub name: String }`. Append `#[serde(default)] pub residents: Vec<PlaceResidentSummaryDto>` to `PlaceDetailView` and `#[serde(default)] pub total_stages: Option<u32>` to `QuestSummaryDto`. | `RC6_05`: `sim-session/src/views/craft_abode_extra.rs:248` populates living residents from `db.by_place(lid)`; `sim-session/src/views/story.rs:174` populates `total_stages` from quest template.<br>`RC6_08`: remove casts in `quests/route.tsx:71` & `QuestCards.tsx:28`. |
| **C-12** (`RC601-P3-02`) | `1A`: `v2/crates/sim-api/src/{settings.rs:76-112, command.rs:410-415}` | Add `#[ts(optional = nullable)]` on all 16 `Option<T>` fields of `SettingsPatch` and `#[ts(optional)]` on `Command::BarterCommit.{player_boot_lt, npc_boot_lt}`. | `RC6_08`: partial `SettingsPatch` calls and omitted boot fields typecheck cleanly without dummy `null` padding. |
| **C-13** (`RC601-P2-05`) | `1A`: `v2/crates/sim-api/src/settings.rs:48-66` | `SettingsView::default()` audio buses set to `80/80/80/80/80` (matching oracle & live `assets/data/ui_windows.json`). | `RC6_08`: align `DEFAULT_SETTINGS` in `v2/apps/web/src/ui/shell/shared_session.ts:26-30` to `80/80/80/80/80`. |
| **C-14** (`RC601-P1-03`) | `1A`: `v2/crates/sim-data/src/loader.rs:29-48` (`AssetSource`) | Add defaulted fallible methods `fn try_exists(&self, p: &str) -> SimResult<bool>`, `fn try_exists_in_override(&self, p: &str) -> SimResult<bool>`, `fn try_is_override_path(&self, p: &str) -> SimResult<bool>` (overridden on `FsAssetSource` to propagate `SimError::Invariant`). | `RC6_02`: `sim-rules/src/text/bilingual_overlay.rs:49,56` switches from `source.exists(...)` to `source.try_exists(...)?` so escaping l10n symlinks fail closed. |
| **C-15** (`RC601-P2-19`) | `1B`: `v2/crates/sim-state/src/world_db/mod.rs` (`WorldDb`) | Add `#[serde(skip)] places_tile_epoch: u64` + `#[must_use] pub const fn places_tile_epoch(&self) -> u64`, incremented inside `upsert_place` when inserted or `tile` changes and on `rebuild_indices`. | `RC6_05`: `sim-session/src/ticker/mod.rs:582-586` keys `cached_travel_matrix_sig` on `(db.places.next_id(), db.places.len(), db.places_tile_epoch())`. |
| **C-16** (`HO601-18`, coordinated `RC6_05` + `1B`) | **`RC6_05` owns** `v2/crates/sim-session/src/save.rs:38-47` (`SaveMeta`) | Append `#[serde(default)] pub year: i32` to `SaveMeta { schema_version, year, season, seed, label }`. | `RC6_05`: populate `year: self.year` in `host_io.rs:142`, `lifecycle.rs:135`, `soak_runner.rs:497`, `tests/{adversarial_fuzz,perf_ratchet}.rs`.<br>`1B`: update test literals at `save_world.rs:303,348` (`year` already in scope at line `299`!).<br>`RC6_06`: `apps/desktop/src/main/save-slots.ts:167-189` reads `rec["year"]` (plus `\bY(-?\d+)\b` fallback). |

### Part B — Existing Wave-12 `sim-api` Fields Requiring ZERO Foundation Changes (Pure `sim-session` / `web` Wiring)

- **`AuctionDetailView.player_entered: bool`** (`view_craft_abode.rs:152`) — exists; `RC6_05` must stop hardcoding `false` (`views/craft_abode.rs:580`).
- **`MarketView.{cargo_weight, cargo_capacity, has_shadow_desk, shadow_fence_mult, shadow_lots, claim_box_count}`** (`view_world.rs:416-433`) — all exist; `RC6_05` must populate real live values (`views/world_market.rs:145-184`), NOT convert to `Option<T>`.
- **`DaoSideTreeDto.{free_remaining, free_available}`** (`view_dao.rs:76-82`) — exist; `RC6_05` must wire `desc.free_remaining`/`desc.free_allowance` (`views/dao.rs:405-406,474-475`).
- **`FormationBoardView.{offense_talisman, defense_talisman}`** (`view_fight.rs:86-91`) — exist; `RC6_05` must read from `preset_val` / unified prep store (`views/fight.rs:156-157`).
- **`CharacterView.{co_residing, known_manuals}` & `TieRowDto.co_residing`** (`view_character.rs:167,175`, `view_story.rs:110`) — exist; `RC6_04`/`RC6_05` must populate from `extras["co_residing"]` and `person.techniques`.
- **`WorldLegendsView.{wars, relics}`, `EconomyDetailView.sect_treasuries`, `BarterDetailView.peers`** — exist; `RC6_05` must stop returning `Vec::new()`.
- **`ViewReq::CharacterFinder.{person_ids, location_filter}`** (`view.rs:219-225`) — exist; `RC6_05` must filter BEFORE pagination (`views/observer_god.rs` + `host_dispatch.rs:532-565`).
- **Explicitly NOT added to `sim-api` (stale UI shims to delete in `RC6_08`):** `RefiningDetailView.sealing_job` (`active_multi_job` already carries it, `refining/route.tsx:172-173`), `SectView.cong_phap_manuals` (`SectTreasuryShop.tsx:160-220` loads live `sects_teaching.json`), `WorldSummaryView.at_war` (`player_at_war` already exists at `view.rs:274`).

---

## P0 Root Causes (1)

### `RC601-P0-01` `[Sub-Lane 1A]` `[PRE-EXISTING]` — `PendingModalPayload` omits `WayGlimpse` and `TribulationReward`, causing invisible-blocker softlocks (`glimpse_waiting` / `tribulation_reward_waiting`)
- **Sources:** `R6_X04 P0-03` (`sim-api` slice; companion `sim-session` & `apps/web` wiring in Contract `C-02`)
- **Location:** `v2/crates/sim-api/src/view_lifecycle.rs:301-352`, `v2/crates/sim-api/src/lib.rs`, `v2/packages/bridge-types/{src,dist}/**`
- **Live Proof:** `view_lifecycle.rs:301-345` defines only `None`, `Event`, `Mercy`, `PerkPicker`, `LifeOver`. `sim-session/src/views/lifecycle.rs:677-686` explicitly notes the missing `TribulationReward` variant and falls through to `PendingModalView { has_pending: false, payload: PendingModalPayload::None }`, while `sim-session/src/actions/mod.rs:470-498` and `host_commands.rs:432-447` block all turn progression with `glimpse_waiting`/`tribulation_reward_waiting`. Matches v1 oracle `src/ui/turn_controller.gd:323,463`.
- **Fix Spec:** Import `crate::view_dao::DaoWayOfferDto` into `view_lifecycle.rs` and add `WayGlimpse { offers: Vec<DaoWayOfferDto> }` and `TribulationReward { target_realm_index: i32, rewards: Vec<TribulationRewardDto> }` to `PendingModalPayload`. Regenerate `ts-rs` bindings and rebuild `@ttd/bridge-types`.

---

## P1 Root Causes (12)

### `RC601-P1-01` `[Sub-Lane 1A]` `[REGRESSION]` — `PersonRecord` inserts 9 `skip_serializing_if` fields before `extras`, corrupting/crashing positional `rmp_serde` and breaking legacy tag-2 saves
- **Sources:** `R6_N02-01` *(merged duplicate: `R6_H02 P1-01`)*
- **Location:** `v2/crates/sim-data/src/records_entities.rs:367-395` (vs `v2/crates/sim-session/src/save_sparse_people.rs:190-199`, `v2/crates/sim-session/src/save_world.rs:199-215`)
- **Live Proof:** `records_entities.rs:367-395` declares `gp_access_toggles`..`signature_forged_item_name` (slots `167..=175`) with `#[serde(default, skip_serializing_if = "Option::is_none")]` BEFORE `extras` (slot `176`). `save_sparse_people.rs:190-199` keeps `167 extras` followed by `168..=176`. Positional `rmp_serde` skips `None` fields on encode and decodes strictly by array index, shifting `extras` or later `Some(...)` fields left into `gp_access_toggles` / `bonus_mastery_points` (silent corruption or `invalid type: string, expected i64` crash) and mis-decoding pre-Wave-9 168-slot tag-2 saves.
- **Fix Spec:** Move `pub extras: OrdMap<String, Value>` back to slot `167` immediately after `life_ledger`, followed by the 9 conditional fields at `168..=176`. Remove `skip_serializing_if` from `extras` and slots `168..=175` (retaining `#[serde(default)]` on all 10 fields; optionally keep `skip_serializing_if = "Option::is_none"` only on terminal slot `176`).

### `RC601-P1-02` `[Sub-Lane 1A]` `[REGRESSION]` — Override sharded stem (`manifest_is_override == true`) leaks base shard files via `source.read_bytes`
- **Sources:** `R6_N02-02` *(merged duplicate: `R6_H02 P1-02`)*
- **Location:** `v2/crates/sim-data/src/shard.rs:188-226` (line `224`)
- **Live Proof:** Wave 11 isolated `_meta.json` to override via `manifest_is_override` + `read_bytes_in_override` (`shard.rs:188-199`), yet line `224` calls `source.read_bytes(&shard_path)?`, which falls back to base on both `MemoryAssetSource` (`loader.rs:138-145`) and `FsAssetSource` (`loader.rs:353-359`).
- **Fix Spec:** At `shard.rs:224`, branch on `manifest_is_override`: call `source.read_bytes_in_override(&shard_path)?` when `true` and `source.read_bytes(&shard_path)?` when `false` (preserving single-shard overrides under a base manifest).

### `RC601-P1-03` `[Sub-Lane 1A]` `[REGRESSION]` — `FsAssetSource::exists` / `exists_in_override` / `is_override_path` swallow symlink-escape `SimError::Invariant`
- **Sources:** `R6_N02-03` *(merged duplicate: `R6_H02 P1-03`)*
- **Location:** `v2/crates/sim-data/src/loader.rs:479-493,519-522`, `v2/crates/sim-data/src/l10n.rs:135-156`, `v2/crates/sim-data/src/shard.rs:188-205`
- **Live Proof:** `canonical_file_within` (`loader.rs:321-351`) rejects escaping/broken symlinks with `Err(SimError::Invariant)`, but `exists`, `is_override_path`, and `exists_in_override` flatten `Err` to `false` via `.ok().flatten().is_some()`. Consequently `l10n.rs:138-153` silently falls back to `en` on an escaping `l10n/vi` or `l10n/zh_CN` symlink, and `shard.rs:189-200` silently skips an escaping `_meta.json` symlink.
- **Fix Spec:** Add fallible `try_exists`, `try_exists_in_override`, and `try_is_override_path` (`-> SimResult<bool>`) to `AssetSource` (Contract `C-14`), overridden on `FsAssetSource` to propagate `SimError::Invariant`. In `l10n.rs:fetch_overlay` and `shard.rs:load_sharded_stem`, remove `exists()` pre-checks (eliminating TOCTOU) and invoke `read_bytes`/`read_bytes_in_override` directly, falling back/skipping ONLY on `Err(SimError::NotFound { .. })`.

### `RC601-P1-04` `[Sub-Lane 1A]` `[PRE-EXISTING]` — `TieRowDto` lacks `debt_strength: f64`, forcing `debt_lt` to mix dimensionless favour strength (`0..=100`) with Linh Thach currency
- **Sources:** `R6_N01-09` *(merged duplicate: `R6_H01 P1-1`)*
- **Location:** `v2/crates/sim-api/src/view_story.rs:103-118` (consumers: `sim-session/src/views/story.rs:624-631`, `apps/web/src/ui/windows/relationships/TieCard.tsx:31,86-93`)
- **Live Proof (with scale correction):** `sim-world/src/ties/ties_ops_debt_feud.rs:64,149` stores `s` in hundredths (`0..=10_000`), so `debt_s(...) as f64 / 100.0` is `0.0..=100.0` (note: `R6_N01-09` misstated the quotient as `0.0..=1.0`; `R6_H01 P1-1` verified `0..=100`). Nevertheless, `views/story.rs:625-632` mixes currency (`amount_lt`/`lt`) and dimensionless favour (`debt_s / 100.0`) into `TieRowDto.debt_lt`, and `TieCard.tsx:86-93` formats `debt_lt` via `formatLt(...)` as LT currency while looking for absent `debt_strength`.
- **Fix Spec:** Append `#[serde(default)] pub debt_strength: f64` (`0.0..=100.0`) to `TieRowDto` (Contract `C-03`), narrow `debt_lt` doc to currency debt only (`0.0` when absent), and regenerate `@ttd/bridge-types`.

### `RC601-P1-05` `[Sub-Lane 1A]` `[REGRESSION]` — `TalismanItemDto` omits `slotted`, `slot_index`, and `reserved`, hiding Unslot controls and stranding full talisman pouches
- **Sources:** `R6_X04 P1-04` *(overlaps `R6_H01 P2-2` rollup)*
- **Location:** `v2/crates/sim-api/src/view_craft_abode.rs:237-265` (consumers: `views/craft_abode_workshop.rs:504-530`, `TalismanArsenalTab.tsx:31-38,250-258`)
- **Live Proof:** `TalismanItemDto` emits no slot or reservation fields; `TalismanArsenalTab.tsx:250-257` always evaluates `isSlotted = false` and `isReserved = false`, permanently hiding `"Unslot"`.
- **Fix Spec:** Append `#[serde(default)] pub slotted: bool`, `#[serde(default)] pub slot_index: Option<u32>`, and `#[serde(default)] pub reserved: bool` to `TalismanItemDto` (Contract `C-04`), regenerate `@ttd/bridge-types`.

### `RC601-P1-06` `[Sub-Lane 1A]` `[REGRESSION]` — `ItemCardDto` omits `sealed: bool`, permanently disabling relic unsealing (`dao_an`) in Inventory
- **Sources:** `R6_X04 P1-07` *(overlaps `R6_H01 P2-2` rollup)*
- **Location:** `v2/crates/sim-api/src/view_character.rs:181-225` (consumers: `views/character_inventory.rs:184-210`, `inventory_helpers.ts:196-199`)
- **Live Proof:** `ItemCardDto` has no `sealed` field; `InventoryDetailPane.tsx:105` filters unseal targets via `isSealedRelicCandidate(it)` (`sealed === true`), always yielding `[]` and locking the `Use` button.
- **Fix Spec:** Append `#[serde(default)] pub sealed: bool` to `ItemCardDto` (Contract `C-05`), regenerate `@ttd/bridge-types`.

### `RC601-P1-07` `[Sub-Lane 1A]` `[REGRESSION]` — `SectWarDto` omits `is_vassal: bool`, making Sect vassal diplomacy (`Demand Tribute` / `Reassure`) permanently unreachable
- **Sources:** `R6_X04 P1-08` *(overlaps `R6_H01 P2-2` rollup)*
- **Location:** `v2/crates/sim-api/src/view_world.rs:45-56` (consumers: `views/world.rs:103-165`, `SectActionDialogs.tsx:87,152-153`)
- **Live Proof:** `SectWarDto` only carries `{ sect_id, sect_name, status, relation_score }`; `views/world.rs:116-162` never emits `"vassal"` or inspects `lord_id`, so `SectActionDialogs.tsx:152-153` permanently hides both vassal levers.
- **Fix Spec:** Append `#[serde(default)] pub is_vassal: bool` to `SectWarDto` (Contract `C-06`), regenerate `@ttd/bridge-types`.

### `RC601-P1-08` `[Sub-Lane 1B]` `[PRE-EXISTING]` — `save_world.rs` skips `f64` finiteness validation on `RegionRecord.{population, pop_units}` (Tag-3 & Tag-2) and all hot-table `f64` fields on Tag-2 decode
- **Sources:** `R6_N06 #1` *(merged duplicate: `R6_H06 F-03`)*
- **Location:** `v2/crates/sim-session/src/save_world.rs:73-114, 193-220` (`RegionRecord` fields at `records_world.rs:341,343`)
- **Live Proof:** `RestRef` (`save_sparse.rs:46`) serializes `regions` via `rmp_serde` (allowing raw IEEE-754 `NaN`/`Inf`), yet `check_rest_finiteness` (`save_world.rs:73-114`) omits `db.regions.{population, pop_units}`. On the Tag-2 branch (`save_world.rs:193-206`), `WorldSaveOwned::deserialize` bypasses `save_sparse_io::Reader::f64` for `people`, `items`, `places`, `provinces`, `ratings`, `rating_pending`, and `rating_current`.
- **Fix Spec:** Add `db.regions` (`population`, `pop_units`) checks to `check_rest_finiteness`. Add `check_hot_tables_finiteness(session, db) -> SimResult<()>` invoked exclusively on the Tag-2 (`owned.tag == WORLD_SAVE_TAG`) branch of `decode_world_ttd2`. Do NOT call `db.ledger.check_finite()` inside `encode_world_ttd2` (preserves `adversarial_fuzz.rs:300-335`).

### `RC601-P1-09` `[Sub-Lane 1B]` `[REGRESSION]` — Empty `MarketKey("")` accepted by `check_holder_id` / `hold_fee` / `import_money_table`, permanently bricking escrow release & audit (plus missing `hold_fee` overflow check)
- **Sources:** `R6_N06 #2` *(merged duplicate: `R6_H06 F-08`)*
- **Location:** `v2/crates/sim-state/src/ledger/mod.rs:726-737`, `v2/crates/sim-state/src/ledger/escrow.rs:29-46,191-207`, `v2/crates/sim-state/src/import_tables.rs:64-83,465`
- **Live Proof:** Wave 9–12 hardened `parse_holder_token` (`escrow.rs:194-206`) to reject `"pool:"`/`"stash:"`, yet `check_holder_id` (`ledger/mod.rs:726-737`) and `import_money_table` (`import_tables.rs:64-83`) accept `MarketKey("")`. `hold_fee(lot, &Holder::Pool(MarketKey("")), n)` succeeds, debits the empty pool, and stores `payer: "pool:"`, which permanently breaks `release_fee`, `check_escrow_invariant`, and `decode_world_ttd2`. Additionally, `hold_fee` mutates payer balance (`escrow.rs:37`) before adding `self.escrow_deposited += amt` (`escrow.rs:38`) with no overflow check. *(Note: do NOT reject `"mk:"`-prefixed keys in `check_holder_id` — live test `sim-story/tests/story_engine_events.rs:599` uses `MarketKey("mk:s1")`.)*
- **Fix Spec:** Reject `Holder::Pool(k) | Holder::Stash(k) if k.0.is_empty()` in `check_holder_id`; reject empty `rest` in `import_money_table` (`lines 64, 74`) and empty `sid` in `import_misc_tables` (`line 465`); pre-validate `checked_f64_add(self.escrow_deposited, amt, "escrow_deposited")?` in `hold_fee` before mutating payer balance or inserting the hold.

### `RC601-P1-10` `[Sub-Lane 1B]` `[PRE-EXISTING]` — `MoneyLedger` launders `NaN` balances to `0.0` while minting/crediting stones, omits pre-mutation `f64` overflow checks, and clamps/rounds whole stones (`> 2^53` / `>= 2^63`)
- **Sources:** `R6_N06 #3` *(merged duplicates: `R6_H06 F-01`, `R6_H06 F-02`, `R6_H06 F-04`)*
- **Location:** `v2/crates/sim-state/src/ledger/{mod.rs:338-462,739, escrow.rs:29-46, batch.rs:44-81,181-235,255-320}`
- **Live Proof:** In Rust IEEE-754, `f64::NAN < amt == false`, `amt.min(f64::NAN) == amt`, and `(f64::NAN - amt).max(0.0) == 0.0`. Across `transfer`, `burn`, `hold_fee`, `pay_out_npcs`, `collect_in_npcs`, `burn_many_npcs`, and `refund_person_deposit`, a `NaN` source balance is overwritten with `0.0` while crediting `to` / inserting a redeemable `EscrowHold` / booking `burned`! Furthermore, `transfer`, `mint`, `burn`, `add_counter`, `pay_out_npcs`, and `settle_npc_baskets_and_stones_batch` omit destination/counter `is_finite()` overflow checks before debiting `from`; `hold_fee` accepts `whole_stones > 2^53` (losing integer exactness in `f64`), and `gmath::to_int(raw_amount.floor()) as f64` (`mod.rs:340,396,425`) silently clamps finite `raw_amount >= 2^63` to `i64::MAX`.
- **Fix Spec:** Extract `v2/crates/sim-state/src/ledger/checked_math.rs` (`MAX_EXACT_WHOLE_STONES: i64 = 1_i64 << 53`, `checked_f64_add`, `checked_player_whole_stones`). Fail closed with `Err(SimError::Invariant)` whenever `!available.is_finite()` at the top of all 7 debit/batch paths; validate destination balance, `player_net`, `escrow_deposited`, and target `moved`/`minted`/`burned` counter sums BEFORE mutating any balance; enforce `whole_stones <= MAX_EXACT_WHOLE_STONES` in `hold_fee` and `raw_amount < (1_u64 << 53) as f64` on player whole-stone rounding.

### `RC601-P1-11` `[Sub-Lane 1B]` `[REGRESSION]` — `import_people` defaults omitted `"alive"` to `true` for ledger seeding while `PersonRecord` decodes `alive` as `false`
- **Sources:** `R6_N06 #4` *(merged duplicate: `R6_H06 F-05`)*
- **Location:** `v2/crates/sim-state/src/import_tables.rs:144-162` (oracle: `money_ledger.gd:520-521,567-569`)
- **Live Proof:** `import_tables.rs:145` evaluates `obj.get("alive").and_then(Value::as_bool).unwrap_or(true)` (seeding `linh_thach` into `M`), then line `161` decodes `obj` into `PersonRecord` (`#[serde(default)]` -> `alive: false`), producing a dead record excluded from `db.living()` that holds a live balance in `M`.
- **Fix Spec:** Before reading `is_alive` in `import_people`, insert `"alive": Value::Bool(true)` into `obj` when `!obj.contains_key("alive")` (matching v1 `money_ledger.gd:567`), and reject non-bool `"alive"` with `SimError::SaveCorrupt`.

### `RC601-P1-12` `[Sub-Lane 1B]` `[PRE-EXISTING]` — `import_auctions` drops v1 player `reserved_listing_fee` escrow, draining market pools (`M`) on settlement/cancellation
- **Sources:** `R6_N06 #5`
- **Location:** `v2/crates/sim-state/src/import_tables.rs:395-425`, `v2/crates/sim-state/src/import_json.rs:460-470`, `v2/crates/sim-state/src/ledger/escrow.rs` (consumer: `v2/crates/sim-world/src/auctions/clearing_settle.rs:124-175`)
- **Live Proof:** Oracle `market_auctions_clearing.gd:441-466` deducts `listing_fee` directly from `c.linh_thach` (outside `M`, 0 pool transfer) and stores `reserved_listing_fee` without `"escrow_held"`. Live `clearing_settle.rs:124-175` checks `escrow_held` and `FeeLotKey(format!("{auc_id_s}:{lot_id}"))`; when `escrow_held` is absent, v2 runs `refund_person_deposit_scoped`, draining `pool:s*`/`sect:s*` (`M`). (`y200_prestate.json` had `0` active player consignments, masking the bug.)
- **Fix Spec:** Add `MoneyLedger::seed_escrow_hold(&mut self, lot: FeeLotKey, payer: &Holder, whole_stones: i64) -> SimResult<()>` (credits `escrow_deposited` and inserts `EscrowHold` without double-debiting the already-debited player purse; `PLAYER_TOKEN` holds stay outside `M`, preserving Formula H `gap == 0`). Pass `player_id: Option<PersonId>` into `import_auctions`; for each non-settled auction lot (`status == "pending"`, auction status `"announced"`/`"open"`) with `reserved_listing_fee > 0`, `consignor_id == player_id`, and `escrow_held != Some(true)`, call `seed_escrow_hold(FeeLotKey(format!("{aid}:{lot_id}")), &Holder::Player, reserved_fee)` and set `lot["escrow_held"] = Value::Bool(true)`.

---

## P2 Root Causes (21)

### Sub-Lane `1A` P2s (13)

- **`RC601-P2-01` `[REGRESSION]` (`R6_N01-11`, merged `R6_X04 P2-02` [sim-api]): `AbodeDetailView` omits `is_rented`/`can_leave_abode` and defaults `price_mult` to `0.0` instead of `1.0`.**
  - *Location:* `v2/crates/sim-api/src/view_craft_abode.rs:55-84`.
  - *Fix:* Add `fn default_price_mult() -> f64 { 1.0 }` + `#[serde(default = "default_price_mult")]` on `price_mult`; append `#[serde(default)] pub is_rented: bool` and `#[serde(default)] pub can_leave_abode: bool` (Contract `C-07`); regenerate `@ttd/bridge-types`.
- **`RC601-P2-02` `[REGRESSION]` (`R6_X04 P2-03`, merged `R6_X04 P3-01`): `WorldSummaryView` omits `playthrough_status` and location climate/biome fields (`biome`, `region_name`, `climate_band`, `temp_c`).**
  - *Location:* `v2/crates/sim-api/src/view.rs:238-281`, `v2/crates/sim-api/src/view_tests.rs`.
  - *Fix:* Append `#[serde(default)]` `playthrough_status: String`, `biome: Option<String>`, `region_name: Option<String>`, `climate_band: Option<String>`, `temp_c: Option<f64>` (Contract `C-08`; do NOT add `at_war` since `player_at_war` already exists); update `view_tests.rs` positional-18 compatibility test; regenerate `@ttd/bridge-types`.
- **`RC601-P2-03` `[REGRESSION]` (`R6_X04 P2-04`): `ObserverDashboardView` omits `sandbox_enabled`, `milestones`, `arcs`, and `memorials`.**
  - *Location:* `v2/crates/sim-api/src/view_observer_god.rs:175-215`, `v2/crates/sim-api/src/lib.rs`, `v2/packages/bridge-types/src/index.ts`.
  - *Fix:* Define & export `ObserverWatchlistItemDto { id: String, name: String, subtitle: String, star_level: u8 }`, append `sandbox_enabled`, `milestones`, `arcs`, `memorials` with `#[serde(default)]` (Contract `C-09`), regenerate `@ttd/bridge-types`.
- **`RC601-P2-04` `[REGRESSION]` (`R6_X04 P2-05` [sim-api]): `SuccessionDetailView` omits `playthrough_mode: String`.**
  - *Location:* `v2/crates/sim-api/src/view_lifecycle.rs:139-172`.
  - *Fix:* Append `#[serde(default)] pub playthrough_mode: String` (Contract `C-10`), regenerate `@ttd/bridge-types`.
- **`RC601-P2-05` `[PRE-EXISTING]` (`R6_N01-14`, merged `R6_H01 P2-3`): `SettingsView::default()` audio defaults (`100/80/70/90/85`) diverge from v1 oracle `ui_windows.json` (`80/80/80/80/80`), and invalid non-empty `tooltip_lock` wipes all lock gestures.**
  - *Location:* `v2/crates/sim-api/src/settings.rs:48-66,163-171`.
  - *Fix:* Change all 5 default audio buses to `80` (Contract `C-13`); in `apply_patch`, when `modes` is non-empty and allowlist filtering yields `deduped.is_empty()`, keep existing `self.tooltip_lock` unchanged (still allowing explicit `Some(vec![])` to clear).
- **`RC601-P2-06` `[REGRESSION]` (`R6_N02-04`): `load_checks.rs:385` defaults omitted `dynamic_ages.era_modifier_cap` to `0.15` instead of oracle `0.20`, rejecting all 6 live archetypes.**
  - *Location:* `v2/crates/sim-data/src/load_checks.rs:380-385` (oracle `game_data.gd:1098`).
  - *Fix:* Change `.unwrap_or(0.15)` to `.unwrap_or(0.20)` and add an omission test against live archetypes.
- **`RC601-P2-07` `[PRE-EXISTING]` (`R6_N02-06`, merged `R6_H02 P2-04`): `ingest_dao.rs` lacks bounds checks on Dao Way `edges_pack`/`start_id`/`mod_row`/`facet`/zero `node_count`/`edge_count` and `dao_do_map.starts`, and `parse_dao_mods_pack` silently drops malformed rows and accepts `NaN`/`Inf`.**
  - *Location:* `v2/crates/sim-data/src/ingest_dao.rs:142-149,179-217,316-346,388-389,437-485`.
  - *Fix:* Return `SimResult` from `parse_dao_mods_pack` failing closed on malformed `stat:val`, empty `stat`, or non-finite `value`/`w`; validate `start_id`, `edge.{from,to}`, `mod_row`, `facet`, present `node_count`/`edge_count` (even `0`), and `dao_do_map.starts` membership in `seen_ids`.
- **`RC601-P2-08` `[PRE-EXISTING]` (`R6_H02 P1-04`, re-triaged to P2): `check_cast_ratings_digest` skips entry sanity checks (`base.is_finite()`, `realm <= 4`, `!sig.is_empty()`) and does not recompute SHA-256 `asset_digest`.**
  - *Location:* `v2/crates/sim-data/src/load_checks.rs:149-221`, `v2/crates/sim-data/src/ingest_meta.rs:339-366`.
  - *Fix:* Without touching write-locked `sim-data/Cargo.toml`, validate `entry.base.is_finite()`, `entry.realm <= 4`, and `!entry.sig.is_empty()` across all `cr.entries` in `check_cast_ratings_digest`; track full SHA-256 content recomputation for `sim-session` (which already links `sha2`) or a lock-approved follow-up.
- **`RC601-P2-09` `[PRE-EXISTING]` (`R6_H02 P2-03`): `check_social_and_ages_configs` omits key v1 cross-field ordering/uniqueness checks from `game_data.gd:795-1164`.**
  - *Location:* `v2/crates/sim-data/src/load_checks.rs:226-434`.
  - *Fix:* Add cross-field ordering & uniqueness checks (`era_min_years <= era_soft_min_years < era_max_years`, `era_margin_lo <= era_margin_hi`, `arc_band_min <= arc_target <= arc_hard_max`, `ambitions[*].realm_min <= realm_max`, duplicate `ambitions[*].id` & `archetypes[*].id`, and allow `version in 1..=999` matching v1).
- **`RC601-P2-10` `[PRE-EXISTING]` (`R6_H02 P2-05`): `FsAssetSource` directory scanners silently skip escaping/dangling symlinks; symlink tests are Unix-only.**
  - *Location:* `v2/crates/sim-data/src/loader.rs:384,432-437,539-544,569-574` (extract to `loader_fs.rs`), `v2/crates/sim-data/tests/loader_and_validation_negatives.rs:369`.
  - *Fix:* Check `symlink_metadata` in `dir_candidates`, `scan_root_layer`, `list_json_files`, and `list_subdirs` and return `Err(SimError::Invariant)` on broken or escaping symlinks; add a Windows symlink/junction test alongside `#[cfg(unix)]`.
- **`RC601-P2-11` `[PRE-EXISTING]` (`R6_H01 P2-6`): `Breakdown` permits non-finite `f64` values that serialize as JSON `null`, violating `Breakdown.ts` / `BreakdownStep.ts`.**
  - *Location:* `v2/crates/sim-core/src/breakdown.rs:96-186`.
  - *Fix:* Add `Breakdown::sanitized_for_wire(&self) -> Self` (and/or finite wire serializer helper for `sim-api` DTOs) coercing non-finite `total`/`value` to `0.0` and non-finite `after`/`pct` to `None`, while preserving exact internal NaN behavior required by `primitives_oracle.rs::clamp_nan_skip`.
- **`RC601-P2-12` `[PRE-EXISTING]` (`R6_H01 P2-7`): `AuctionId::from_str` accepts legacy prefix `"a"`, colliding with oracle `event_stories` prefix `"a"`.**
  - *Location:* `v2/crates/sim-core/src/ids.rs:241-245,293` (oracle `world_db.gd:28,33`).
  - *Fix:* Verified 0 prod callers parse `"a*"` as `AuctionId` (all use `parse_prefixed_id("c", ...)`). Remove `legacy = "a"` from `AuctionId` and update `ids.rs:293` to assert `"a7".parse::<AuctionId>().is_err()`.
- **`RC601-P2-13` `[PRE-EXISTING]` (`R6_H02 P2-01`): Positional `rmp_serde` fragility on `RestRef` persisted records (`SectRecord`, `RegionRecord`, `AuctionRecord`, `StandingRecord`, `GreatProjectRecord`, `QuestBoardRecord`) where `extras` carries `skip_serializing_if`.**
  - *Location:* `v2/crates/sim-data/src/{records_entities_item_sect.rs:297, records_world.rs:353, records_world_aux.rs:58,95,114,177,212,243,282,325}`.
  - *Fix:* Annotate all persisted records with `// WIRE-ORDER FROZEN: keep extras strictly last` and add a positional `rmp_serde` roundtrip test suite in `tests/records_wire_roundtrip.rs` covering every persisted record with empty and non-empty `extras` so future edits cannot silently repeat `RC601-P1-01`.

### Sub-Lane `1B` P2s (8)

- **`RC601-P2-14` `[PRE-EXISTING]` (`R6_N06 #6`): `PERSON_KEYS` rejects valid Godot v3 saves carrying `_pending_auction_refund`.**
  - *Location:* `v2/crates/sim-state/src/{import_keys.rs:77-254, import_tables.rs:155-166}` (oracle `market_auctions_pool.gd:11,1440`; v2 `sim-world/src/auctions/pool_refund.rs:13,76-81`).
  - *Fix:* Add `PERSON_EXTRAS_KEYS: &[&str] = &["_pending_auction_refund"];` and route those keys into `rec.extras` inside `import_people` without pushing to `unconsumed`, keeping `pool_refund.rs:77` working with zero `PersonRecord` schema change.
- **`RC601-P2-15` `[REGRESSION]` (`R6_N06 #7`): Tag-2 `WorldDb::deserialize` and `mark_hook_dirty`/`restore_hook_dirty` omit `MAX_TABLE_ID` bound on `hook_dirty_people`, creating a Tag-2-to-Tag-3 roundtrip brick.**
  - *Location:* `v2/crates/sim-state/src/world_db/mod.rs:593-623, 678-717`.
  - *Fix:* Reject `pid.get() > MAX_TABLE_ID` in `WorldDb::deserialize` (`hook_dirty_people`) and ignore/reject `id.get() > MAX_TABLE_ID` in `mark_hook_dirty` and `restore_hook_dirty` (matching `save_sparse.rs:451-456`).
- **`RC601-P2-16` `[PRE-EXISTING]` (`R6_H06 F-06`): `decode_world_sparse` and `WorldDb::deserialize` skip `id == key` and duplicate-key checks on `ratings` and `RestOwned` maps.**
  - *Location:* `v2/crates/sim-state/src/world_db/{audit.rs, mod.rs:683-716}`, `v2/crates/sim-session/src/save_sparse.rs:442-445, 496-503`.
  - *Fix:* Add `WorldDb::verify_non_table_map_ids(&self) -> SimResult<()>` in `audit.rs` checking `k == rec.id` across `ratings`, `standing`, `markets`, `great_projects`, `event_store.{flags,followups,stories,meta}`, `quests`, `quest_boards`, `quest_meta`, invoked from both `WorldDb::deserialize` and `decode_world_sparse`; reject duplicate keys in `save_sparse.rs:442-445`.
- **`RC601-P2-17` `[PRE-EXISTING]` (`R6_H06 F-07`): `import_json.rs` skips unconsumed-key auditing on `rating_pending`/`rating_current` and fails on saves carrying both `"map_lens"` and `"observer_map_lens"`.**
  - *Location:* `v2/crates/sim-state/src/{import_keys.rs, import_json.rs:363-375, session_state.rs:101}`.
  - *Fix:* Add `RATING_BATCH_KEYS`, `RATING_PANEL_KEYS`, `RATING_PANEL_RESULT_KEYS` allowlists in `import_keys.rs` and audit `rating_pending`/`rating_current` in `import_json.rs`; normalize `"map_lens"` into `"observer_map_lens"` on `root["frontend"]` before `serde_json::from_value` (removing `"map_lens"` when `"observer_map_lens"` is already present or rejecting conflicting values).
- **`RC601-P2-18` `[PRE-EXISTING]` (`R6_H06 F-09`): `Writer::put_val` lacks `MAX_MSGPACK_DEPTH` recursion guard.**
  - *Location:* `v2/crates/sim-session/src/save_sparse_io.rs:208-283`.
  - *Fix:* Thread `depth: usize` (initialized to `MAX_MSGPACK_DEPTH = 128`) through `put_val`, latching `self.error` and returning immediately when `depth == 0`.
- **`RC601-P2-19` `[PRE-EXISTING]` (`R6_X03 X03-19` [sim-state]): `WorldDb` lacks a `places_tile_epoch` counter, causing `TravelCostMatrix` cache to go stale on in-place ruin tile recycling.**
  - *Location:* `v2/crates/sim-state/src/world_db/{mod.rs, setters.rs}` (Contract `C-15`).
  - *Fix:* Add `#[serde(skip)] places_tile_epoch: u64` + `pub const fn places_tile_epoch(&self) -> u64`, incrementing whenever `upsert_place` inserts a place or changes `place.tile` and inside `rebuild_indices`.
- **`RC601-P2-20` `[PRE-EXISTING]` (`R6_N06 #8`): `encode_world_sparse` performs ~18,300+ avoidable heap allocations and deep `PersonTechDefRecord` scans per Y200 save (including 9,409 dead `String` clones).**
  - *Location:* `v2/crates/sim-session/src/{save_sparse.rs:167-218, save_sparse_io.rs:338-344, save_sparse_people.rs}`.
  - *Fix:* Replace `Vec<Vec<(String, Option<u32>)>>` with a flat `Vec<Option<u32>>` sliced `&[Option<u32>]` per person; add an `Arc::as_ptr(arc) as usize` pointer-identity fast cache before structural fallback; key `pool_by_key` by borrowed `&str`.
- **`RC601-P2-21` `[PRE-EXISTING]` (`R6_N06 #9`): `WorldDb::detach_person_indices` scans `living` (5,112 rows) and spatial/sect buckets linearly on dead people, and `retain_remove` scans sorted index `Vec`s linearly.**
  - *Location:* `v2/crates/sim-state/src/world_db/indices.rs:108-127, 368-371`.
  - *Fix:* Short-circuit `if !p.alive { return; }` at top of `detach_person_indices` (verified dead people are never in `living`/`by_sect`/`by_place`/`by_province`/`by_clan`); add `remove_ordered` using `binary_search_by_key` on `table.order_slot(id)` with linear fallback and wire across `indices.rs` / `setters.rs`.

---

## P3 Root Causes (16)

### Sub-Lane `1A` P3s (11)

- **`RC601-P3-01` `[PRE-EXISTING]` (`R6_N01-15`):** `v2/packages/bridge-types/dist/generated/*.d.ts` has 147 extensionless relative imports incompatible with `NodeNext` (`apps/desktop/tsconfig.json`). Add a deterministic post-export `.js` extension rewriter in `bridge-types` (`scripts/fix_generated_extensions.mjs`) wired into `package.json`.
- **`RC601-P3-02` `[PRE-EXISTING]` (`R6_N01-16`, merged `R6_H01 P3-1` + `sim-api` half of `R6_N01-08`):** Add `#[ts(optional = nullable)]` to all 16 `Option<T>` fields of `SettingsPatch` (`settings.rs:76-112`) and `#[ts(optional)]` to `Command::BarterCommit.{player_boot_lt, npc_boot_lt}` (`command.rs:410-415`) (Contract `C-12`).
- **`RC601-P3-03` `[REGRESSION]` (`R6_X04 P3-02`):** Add `PlaceResidentSummaryDto { person_id, name }` + `PlaceDetailView.residents` (`view_craft_abode.rs:456-490`) and `QuestSummaryDto.total_stages: Option<u32>` (`view_story.rs:11-35`) (Contract `C-11`).
- **`RC601-P3-04` `[PRE-EXISTING]` (`R6_H01 P2-5`, re-triaged to P3; + `frontend_block.rs:85` doc from `R6_N01-12`/`R6_H01 P2-1`):** Add `OrdMap::eq_ordered(&self, other: &Self) -> bool` and document `PartialEq` order-insensitivity (`ord_map.rs:9-11`); update `AutoPauseConfig.preset` doc to include `"everything"` and document `TravelerScope::All` as an intentional v2 superset (`frontend_block.rs:22,85`).
- **`RC601-P3-05` `[PRE-EXISTING]` (`R6_H01 P3-3`):** Trim trailing `EMPTY_SLOT` entries and `shrink_to_fit` `Table::slot_of` in `Table::compact()` when `capacity > 4 * len.max(1024)` (`sim-core/src/table.rs:216-229`).
- **`RC601-P3-06` `[PRE-EXISTING]` (`R6_H01 P3-4`):** Add `readonly domainCode?: string;` to `SimError` in `v2/packages/bridge-types/src/client.ts:17-20` and document `SetFrontendBlock` deprecation.
- **`RC601-P3-07` `[PRE-EXISTING]` (`R6_N02-07`):** Check `data.vfx_recipes.alias(k.clone(), def_id)` return value in `v2/crates/sim-data/src/registry_ingest.rs:341` and fail closed with `SimError::Invariant` on cross-bucket bare-ID collision.
- **`RC601-P3-08` `[REGRESSION]` (`R6_N02-08`, merged `R6_H02 P3-04`, `R6_H02 P3-05`):** Update stale doc comments in `defs_social.rs:16`, `defs_story.rs:136` (variant 0, not `\n`-joined), `ingest_dao.rs:46`, `ingest_story.rs:301`, `ingest_social.rs:142-143`, and `l10n.rs:3,14-17` (sparse `vi` overlays + `vi`/`zh_CN` -> `en` fallback).
- **`RC601-P3-09` `[PRE-EXISTING]` (`R6_H02 P3-01`):** Migrate `L10nOverlay::entries` (`sim-data/src/l10n.rs:44`) from `OrdMap<String, Value>` to `OrdMap<String, DataVal>` in a coordinated pass with `sim-rules` (`bilingual_overlay.rs`, `prose_overlay.rs`, `tier2.rs`).
- **`RC601-P3-10` `[PRE-EXISTING]` (`R6_H02 P3-02`):** Widen static gameplay-formula `f32` fields (`cooldown`, `cost_share`, `weight`, `livability`, `density`) in `sim-data` to `f64` (coordinated with `sim-combat`/`sim-rules`/`sim-world` callers; keep `f32` for map/UI coordinates only).
- **`RC601-P3-11` `[PRE-EXISTING]` (`R6_H02 P3-03`):** Deduplicate `parse_tile_pair` / reject non-integral float truncation (`ingest_util.rs:172-183`), align `opt_u32` vs `req_u32` integral-float policy (`registry_ingest.rs:385-404`), bound `FsAssetSource` file reads with `Read::take(MAX_ASSET_FILE_BYTES + 1)` (`loader_fs.rs`), and reject trailing `.`/space & Windows reserved device names in `validate_logical_path` (`loader.rs:94-106`).

### Sub-Lane `1B` P3s (5)

- **`RC601-P3-12` `[REGRESSION]` (`R6_N06 #10`):** `hydrate_item` (`hydrate_godot/mod.rs:299-303`) expands legacy `item.def._tref` into `item["def"]`, which `ITEM_KEYS` then rejects as unconsumed. Merge expanded `item["def"]` fields onto `item` (or allowlist `"def"` into `ItemRecord.extras` in `import_items`) and add an end-to-end `import_godot_json_save` test.
- **`RC601-P3-13` `[PRE-EXISTING]` (`R6_H06 F-10`):** In `save_sparse_session.rs:296-298`, reject truncated 38-element `SessionLightOwned` arrays (`(Some(_), None)` -> `de::Error::invalid_length(38, &self)`), accepting strictly 37 or 39 elements.
- **`RC601-P3-14` `[PRE-EXISTING]` (`R6_H06 F-11`):** In `world_db/setters.rs:106-113` (`try_switch_player`), validate `old` and `to` `<= MAX_TABLE_ID` BEFORE clearing `people[*].is_player` so `is_player` flags and `ledger.player_id()` can never desync.
- **`RC601-P3-15` `[PRE-EXISTING]` (`R6_H06 F-12`):** Enforce `season_start_m >= -NEGATIVE_BALANCE_TOLERANCE` in `MoneyLedger::check_finite()` (`ledger/mod.rs:564-571`), and document/verify `audit_ledger_parity()` expectation on standalone `WorldDb::deserialize` callers.
- **`RC601-P3-16` `[PRE-EXISTING]` (`R6_H06 F-13`):** Reject duplicate map keys (`map.insert(k, v).is_some()`) with `Err(corrupt("duplicate map key"))` in sparse binary map readers (`save_sparse_io_reader.rs:222-227,272-277,302-321,368-420`, `save_sparse_world.rs:26-50,527-530`).

---

## Mandatory Regression Test Specs (Every P0 & P1 — 13 Specs)

| RC ID | Lane | Test File & Function Name | Exact Setup & Assertions (Must Fail Pre-Fix, Pass Post-Fix) |
|---|---|---|---|
| **`RC601-P0-01`** | `1A` | `v2/crates/sim-api/src/view_tests.rs::pending_modal_serializes_way_glimpse_and_tribulation_reward` | Construct `PendingModalView` with `PendingModalPayload::WayGlimpse { offers }` and `PendingModalPayload::TribulationReward { target_realm_index: 2, rewards }`; verify serde tag `"kind": "way_glimpse"` / `"tribulation_reward"`, `export_all_bindings()` succeeds, and generated `PendingModalPayload.ts` contains both union arms with `0 bigint`. |
| **`RC601-P1-01`** | `1A` | `v2/crates/sim-data/tests/records_wire_roundtrip.rs::person_record_positional_rmp_roundtrip_and_legacy_168_slot_extras` | (a) Encode `PersonRecord` via positional `rmp_serde::encode::to_vec` with `gp_access_toggles: None`, `bonus_mastery_points: None`, `avatar_way_id: Some("ky_go")`, `milestone_founded_clan: Some(true)`, and non-empty `extras: {"k": 1}`; decode and assert exact field equality (no shift, no crash). (b) Construct a 168-slot positional MessagePack array with slot `167` holding `{"legacy": 7}` and assert `PersonRecord` decodes `extras["legacy"] == 7` and `gp_access_toggles == None`. |
| **`RC601-P1-02`** | `1A` | `v2/crates/sim-data/tests/loader_and_validation_negatives.rs::override_sharded_stem_rejects_missing_override_shard_without_base_fallback` | Seed `MemoryAssetSource` with base `s/_shard_manifest.json` + `s/p0.json` and override `s/_shard_manifest.json` referencing `p0.json` WITHOUT override `s/p0.json`; assert `load_logical_stem` returns `Err(SimError::NotFound)`. Also assert single-shard override WITHOUT override manifest still merges base + overridden shard. |
| **`RC601-P1-03`** | `1A` | `v2/crates/sim-data/tests/loader_and_validation_negatives.rs::fs_source_rejects_escaping_l10n_and_shard_meta_symlinks` | Create escaping symlinks at `override/l10n/vi/ui_terms.json` (with valid `base/l10n/en/ui_terms.json`) and `override/<stem>/_meta.json`; assert `L10nOverlayLoader::load_domain(Locale::Vi, "ui_terms")` and `load_logical_stem` both fail closed with `Err(SimError::Invariant)` instead of falling back to `en` or skipping `_meta.json`. |
| **`RC601-P1-04`** | `1A` | `v2/crates/sim-api/src/view_tests.rs::tie_row_dto_defaults_debt_strength_separately_from_debt_lt` | Deserialize a legacy `TieRowDto` payload omitting `debt_strength` (asserts `debt_strength == 0.0`), and construct a live `TieRowDto { debt_strength: 45.0, debt_lt: 0.0, .. }` verifying both fields export to `TieRowDto.ts` as `number`. |
| **`RC601-P1-05`** | `1A` | `v2/crates/sim-api/src/view_tests.rs::talisman_item_dto_defaults_and_exports_slot_fields` | Deserialize a legacy `TalismanItemDto` payload omitting `slotted`/`slot_index`/`reserved` (asserts `false`/`None`/`false`); verify populated `{ slotted: true, slot_index: Some(1), reserved: true }` roundtrips and exports to `TalismanItemDto.ts`. |
| **`RC601-P1-06`** | `1A` | `v2/crates/sim-api/src/view_tests.rs::item_card_dto_defaults_and_exports_sealed` | Deserialize a legacy `ItemCardDto` omitting `sealed` (asserts `false`); verify `sealed: true` roundtrips and exports to `ItemCardDto.ts`. |
| **`RC601-P1-07`** | `1A` | `v2/crates/sim-api/src/view_tests.rs::sect_war_dto_defaults_and_exports_is_vassal` | Deserialize a legacy `SectWarDto` omitting `is_vassal` (asserts `false`); verify `is_vassal: true` roundtrips and exports to `SectWarDto.ts`. |
| **`RC601-P1-08`** | `1B` | `v2/crates/sim-session/src/save_world.rs::decode_and_encode_reject_non_finite_region_and_tag2_hot_tables` | (a) Set `RegionRecord { population: Some(f64::NAN), .. }` and assert both `encode_world_ttd2` and tampered Tag-3 `decode_world_ttd2` fail with `SimError::SaveCorrupt` (repeat for `pop_units: Some(f64::INFINITY)`). (b) Craft a Tag-2 archive (`WORLD_SAVE_TAG = 2`) with `PersonRecord { age: f64::NAN, .. }` and another with `ProvinceRecord { infra: Some(f64::INFINITY), .. }` and assert `decode_world_ttd2` rejects both with `SimError::SaveCorrupt`. |
| **`RC601-P1-09`** | `1B` | `v2/crates/sim-state/tests/ledger_hardening.rs::empty_market_key_rejected_and_hold_fee_overflow_is_atomic` | (a) Assert `transfer`, `mint`, `burn`, `hold_fee` reject `Holder::Pool(MarketKey(""))` and `Holder::Stash(MarketKey(""))` with `SimError::Invariant`. (b) Assert `import_godot_json_save` rejects `"pool:"`, `"stash:"`, and `"mk:"` with `SimError::SaveCorrupt`. (c) Seed `escrow_deposited = f64::MAX` and payer balance `100.0`, call `hold_fee(..., 10)`, assert `Err(SimError::Invariant)` AND payer balance remains `100.0` with `escrow_held.is_empty()`. |
| **`RC601-P1-10`** | `1B` | `v2/crates/sim-state/tests/ledger_hardening.rs::nan_source_balance_overflow_and_whole_stone_ceiling_fail_closed` | (a) Seed `f64::NAN` on source in `transfer` (player & NPC), `burn`, `hold_fee`, `pay_out_npcs`, `collect_in_npcs`, `burn_many_npcs`, `refund_person_deposit`; assert EVERY call returns `Err(SimError::Invariant)` without mutating source to `0.0` or crediting receiver/escrow. (b) Seed receiver at `f64::MAX`, debit `10.0` from sender `100.0`; assert `Err(SimError::Invariant)` and sender remains `100.0`. (c) Assert `hold_fee` rejects `(1_i64 << 53) + 1` and player `transfer`/`mint`/`burn` reject `1e20` instead of saturating to `i64::MAX`. |
| **`RC601-P1-11`** | `1B` | `v2/crates/sim-state/tests/ledger_hardening.rs::import_people_missing_alive_defaults_true_on_both_record_and_ledger` | Import a Godot v3 JSON save containing an NPC omitting `"alive"` with `"linh_thach": 42.5` (updating `season_start_m` accordingly); assert `rec.alive == true`, `db.living().contains(&pid)`, `db.ledger.balance(&Holder::Npc(pid)) == 42.5`, and `db.audit().is_ok()`. Also assert `"alive": null` fails with `SimError::SaveCorrupt`. |
| **`RC601-P1-12`** | `1B` | `v2/crates/sim-state/tests/ledger_hardening.rs::import_auctions_seeds_player_reserved_listing_fee_escrow` | Import a Godot v3 JSON save with active player `p1`, an `"open"` auction `"c1"` containing a `"pending"` lot `"lot_1"` with `consignor_id: "p1"`, `reserved_listing_fee: 75`, and no `"escrow_held"` field; assert `db.ledger.check_escrow_invariant().is_ok()`, `db.ledger_gap().abs() < 1e-5`, lot has `escrow_held == true`, and `db.ledger.release_fee(&FeeLotKey("c1:lot_1"))` restores `75.0` to `Holder::Player` with zero debit from `pool:s*`/`sect:s*`. |

---

## Rejected False Positives (`2`) & Rejected Sub-Claims

- **`RC601-FP-01` (`R6_H02 P3-06` — `P3`):** Claimed live data anomalies on `assets/data/combat_library.json["items"]["hs-blunt-back-iron-blade"]` (`arts: []`, `art_tags: [["kim", "sword", "artifact"]]`) and 4 lake places (`190, 191, 192, 194` in `assets/data/world_continent.json` with `kind: "lake"`, `province: None`).
  - *Line-level proof:* Verified live JSON and `sim-combat/src/compiler/build_finalize.rs:154` / `build_helpers.rs:59` (iterates `art_tags` safely without indexing `arts` to grant passive sword-tag synergy for an artless blunt blade). The 4 lakes are natural water features outside administrative provinces by design (`R6_H02` itself notes zero runtime crash).
- **`RC601-FP-02` (`R6_H02 P2-02` — `P2`):** Claimed `#[allow(dead_code)]` on private `GameDataSchemaStub` (`v2/crates/sim-data/src/registry.rs:305`) "fails zero-unapproved-`#[allow]` audit gate."
  - *Line-level proof:* Live `v2/tools/v2_check.py:255-266` inspects `#[allow(...)]` / `#[expect(...)]` strictly for `clippy::*`, `unsafe_code`, and `warnings` (`CLIPPY_LINT_RE` / `UNSAFE_OR_WARNINGS_RE`). `#[allow(dead_code)]` on a `schemars::JsonSchema` derive stub passes `v2_check.py` with `0` violations (confirmed by `R6_N02` PASS).
- **Rejected Sub-Claims Inside Valid Findings (Do NOT Implement):**
  1. `TravelerScope::All` (`R6_N01-12` / `R6_H01 P2-1` sub-claim): Live code proves `TravelerScope::All` is intentionally wired across `MapBottomBar.tsx:74`, `MapLensPopover.tsx:108`, `shell_host_helpers.ts:146`, `views/map_snapshot.rs:121`, and `frontend_block.rs:249,348`. Removing it breaks 5 files; retain and document as v2 superset.
  2. `RefiningDetailView.sealing_job`, `SectView.cong_phap_manuals`, `WorldSummaryView.at_war` (`R6_H01 P2-2` / `R6_X04 P3-01` sub-claims): `active_multi_job`, `SectTreasuryShop` (`sects_teaching.json`), and `WorldSummaryView.player_at_war` already provide these live; delete the stale casts in `RC6_08` instead of bloating `sim-api`.
  3. Rejecting `"mk:"` prefix inside `MoneyLedger::check_holder_id` (`R6_X03 X03-07` cross-check): Live test `v2/crates/sim-story/tests/story_engine_events.rs:599` uses `Holder::Pool(MarketKey("mk:s1"))`; reject only empty `MarketKey("")` in `1B` and fix the double-prefix bug in `sim-session/src/actions/abode_herbs.rs:129` (`RC6_05`).

---

## Cross-Crate Handoffs (`HO601-01..HO601-19` — Non-Foundation Bugs Surfaced in Inputs)

| Handoff ID | Target Lane | Sev & Tag | Sources (Merged Dups) | Summary & Exact Target Locations |
|---|---|---|---|---|
| **`HO601-01`** | `RC6_05` (`sim-session`) | `P0` `[REGRESSION]` | `R6_N01-01` *(dup: `R6_X04 P0-01`)* | `build_auction_detail_for_watched` hardcodes `player_entered: false` (`views/craft_abode.rs:580`), deadlocking all auction bidding. |
| **`HO601-02`** | `RC6_05` (`sim-session`) | `P1` `[REGRESSION]` | `R6_N01-02` *(dups: `R6_X04 P0-05`, `R6_X03 X03-16`)* | `views/world_market.rs:145-184` hardcodes `cargo_weight/capacity=0`, `has_shadow_desk=false`, `shadow_fence_mult=0`, `shadow_lots=[]`, and queries wrong `claim:{pid}` key. |
| **`HO601-03`** | `RC6_05` (`sim-session`) | `P1` `[REGRESSION]` | `R6_N01-03` *(dup: `R6_X02 P1-09`)* | `views/dao.rs:405-406,474-475` hardcodes `free_remaining: 0, free_available: free_spent` on every `DaoSideTreeDto`. |
| **`HO601-04`** | `RC6_04` + `RC6_05` (`sim-story`/`sim-session`) | `P1` `[REGRESSION]` | `R6_N01-04` *(dup: `R6_X04 P0-04`)* | `co_residing` desync across `service.rs:373-417`, `actions/story_life.rs:33-36`, `views/character.rs:205-221`, `views/story.rs:635-641`. |
| **`HO601-05`** | `RC6_05` (`sim-session`) | `P1` `[REGRESSION]` | `R6_N01-05` | `host_dispatch.rs:542-564` applies `person_ids` and `location_filter` AFTER `build_character_finder` pagination, dropping valid matches. |
| **`HO601-06`** | `RC6_05` (`sim-session`) | `P1` `[REGRESSION]` | `R6_N01-06` *(dup: `R6_X04 P1-06`; see `R6_X02 P0-01`)* | `views/fight.rs:156-157` hardcodes `offense_talisman: None, defense_talisman: None` on `FormationBoardView`. |
| **`HO601-07`** | `RC6_08` (`web-ui`) | `P1` `[REGRESSION]` | `R6_N01-07` | 5 TS `Extended*` types narrow `number \| null` to `?: number`; `InsectsTab.tsx:193` renders bogus `"Qi Refining"` on `realm_index: null`. |
| **`HO601-08`** | `RC6_08` (`web-ui`) | `P2` `[REGRESSION]` | `R6_N01-10` | `apps/web/src/l10n/text_norm.ts:250` lacks `if (starter > 0xffff \|\| m > 0xffff) return -1;` parity guard with Rust `sim-core/src/text_norm.rs:433-435`. |
| **`HO601-09`** | `RC6_05` (`sim-session`) | `P2` `[REGRESSION]` | `R6_N01-13` *(dups: `R6_X04 P1-05`, `R6_X04 P2-01`)* | 5 Wave 12 collections stubbed `Vec::new()`: `wars`, `relics` (`views/observer_god.rs:304-305`), `peers`, `sect_treasuries` (`views/craft_abode_extra.rs:128,203`), `known_manuals` (`views/character.rs:254`). |
| **`HO601-10`** | `RC6_05` (`sim-session`) | `P1` `[PRE-EXISTING]` | `R6_H01 P1-2` | `host_views.rs:253-363,396-403` only matches 9 map lens slugs; 5/9 live UI lenses (`danger_beasts`, `trade_routes`, `diplomatic`, `great_projects`, `geography`) & 9/10 oracle lenses fall through to `color_slot`. |
| **`HO601-11`** | `RC6_05` (`sim-session`) | `P2` `[REGRESSION]` | `R6_N01-12` *(dups: `R6_H01 P1-3`, `R6_H01 P2-1`)* | `host_frontend.rs:176-219,241,254-269`: `"quiet"` preset clobbers explicit booleans; clearing `outliner_pins: []` resurrects `outliner_pins_structured`; `focus_baselines_structured` overwrites `focus_baselines`; `"2x"` speed drift. |
| **`HO601-12`** | `RC6_08` (`web-ui`) | `P3` `[PRE-EXISTING]` | `R6_H01 P3-2` | `MapContextMenu.tsx:197-202` writes undeclared `label` onto `OutlinerPinDto` and omits `"p"` -> `"person"` prefix mapping. |
| **`HO601-13`** | `RC6_08` (`web-ui`) | `P1` `[REGRESSION]` | `R6_N01-08` *(dups: `R6_H01 P1-4`, `R6_X04 P1-12`)* | `apps/web/src/ui/windows/barter/route.tsx:44-45` hardcodes stale `BARTER_BOOT_WIRE_SUPPORTED = false` despite live wire + `sim-world` support. |
| **`HO601-14`** | `RC6_05` (`sim-session`) | `P2` `[PRE-EXISTING]` | `R6_H01 P2-4` | `host_commands.rs:31-45` ignores `Command::PassSeason { observer_only }`; either honor safely or document host-authoritative override in `command.rs:42-46`. |
| **`HO601-15`** | `RC6_05` (`sim-session`) | `P3` `[PRE-EXISTING]` | `R6_H01 P3-5` | `actions/economy.rs:163-170` truncates/saturates finite `f64` boot `> 2^53 - 1` via `.floor() as i64`; reject `> 9_007_199_254_740_991.0` with `"invalid_boot"`. |
| **`HO601-16`** | `RC6_04` + `RC6_05` (`sim-story`/`sim-session`) | `P2` `[PRE-EXISTING]` | `R6_N02-05` *(dup: `R6_H02 P2-07`)* | `GameData::templates_released` unread by `sim-story/src/data_cache.rs:115-160` (cold-cache poisoning) and `sim-session/src/god_mode/ops_world.rs:101-119` (dead fallback). |
| **`HO601-17`** | Data / Housekeeping (Serial Barrier) | `P2` `[PRE-EXISTING]` | `R6_H02 P2-06` | 132/236 `assets/data/**/*.json` files contain CRLF violating `.gitattributes:33` (`l10n/zh_CN/` stays under `zh_CN` pipeline rules). |
| **`HO601-18`** | `RC6_05` + `RC6_06` (`sim-session`/`desktop`) | `P1` `[REGRESSION]` | `R6_X04 P1-03` | `SaveMeta` (`sim-session/src/save.rs:38-47`) lacks `year: i32`, causing Desktop manual save slots (`save-slots.ts:167-189`) to display `Y0` after restart (Contract `C-16`, coordinated with `1B` `save_world.rs:303,348`). |
| **`HO601-19`** | `RC6_05` + `RC6_03` (`sim-session`/`sim-world`) | `P1` `[PRE-EXISTING]` | `R6_X03 X03-10` | `ObserverWatch`/`ObserverPinReplay` (`actions/observer.rs:112-167`) mutate ephemeral `SimHost` fields instead of `db.world.w_observer_state` (already persisted by `save_sparse_world.rs`) and `p.observer_watched` (`duels.rs:333`). |
