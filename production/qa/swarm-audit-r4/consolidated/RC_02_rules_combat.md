# RC_02: Consolidated Root-Cause Plan — sim-rules & sim-combat
RAW_INPUT: P0=10 P1=38 P2=45 P3=39
ROOT_CAUSES: P0=5 P1=10 P2=15 P3=9 FALSE_POSITIVES=5 DUPLICATES_MERGED=55

> **Lane:** RC_02 — Rules & Combat (`v2/crates/sim-rules`, `v2/crates/sim-combat`, RSS Diet, Tribulation)
> **Sources Interrogated (7 files, 132 raw findings):** `R4_N03.md` (1/3/5/4 = 13), `R4_H03.md` (2/6/6/6 = 20), `R4_N04.md` (3/5/5/5 = 18), `R4_H04.md` (0/6/10/7 = 23), `R4_N05.md` (0/2/6/4 = 12), `R4_H05.md` (0/1/4/6 = 11), `R4_C02.md` (4/15/9/7 = 35).
> **Oracle Verified:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\` + `native\fight_core\src\` + live `assets/data/*.json` & `assets/data/l10n/{en,vi,zh_CN}/*.json`.
> **Accounting Reconciliation (`100%` of 132 raw findings):**
> - **RC_02 Root Causes (`sim-rules` & `sim-combat`):** **39** (`P0=5, P1=10, P2=15, P3=9`)
> - **Cross-Crate Handoffs (`sim-session` → RC_05, `sim-world` → RC_04):** **33** (`P0=2, P1=19, P2=7, P3=5`; covers 35 raw findings with 2 internal duplicates merged)
> - **Rejected False Positives (v1-exact non-bugs):** **5** (`FP-01..FP-05`)
> - **Duplicates / Shared-Cause Symptoms Merged:** **55** (`53` into RC_02 + `2` into Cross-Crate Handoffs)
> - **Check:** `39 + 33 + 5 + 55 = 132` (0 missing, 0 double-counted).

## LOC Ceiling Watchlist (`<= 780` LOC Hard Cap)

| File | Current LOC | Planned Split / Net Effect |
|---|---:|---|
| `v2/crates/sim-rules/tests/rules_core_tests.rs` | **813** (OVER) | **`RC02-P0-02`**: Split into `rules_core_tests.rs` (~470) + `rules_crafting_tests.rs` (~360). |
| `v2/crates/sim-combat/src/tribulation.rs` | **780** (0 headroom) | **`RC02-P1-01`**: Extract settlement (`TalismanUsage`, `TalismanSettleInput/Plan`, `settle_talismans`, `keep_chance`, `roll_keep`) into `v2/crates/sim-combat/src/tribulation_settle.rs` (~240 LOC) and re-export; drops `tribulation.rs` to ~540 LOC before `RC02-P1-01`/`P1-02` edits. |
| `v2/crates/sim-rules/src/dao/way.rs` | **772** (8 headroom) | **`RC02-P0-01`**: Delete pasted lines `309-337` → **743 LOC** (+29 headroom). |
| `v2/crates/sim-rules/src/text/prose_overlay.rs` | **731** (49 headroom) | **`RC02-P1-08`**: Extract static exclusion banks & alias/slug tables into `v2/crates/sim-rules/src/text/prose_tables.rs` (~180 LOC) so `prose_overlay.rs` drops to ~650 LOC. |
| `v2/crates/sim-combat/src/compiler/sim_build.rs` | **754** (26 headroom) | `RC02-P2-05` (+15) + `RC02-P3-09` (-4) → ~765 LOC. |
| `v2/crates/sim-rules/src/dao/tree.rs` | **752** (28 headroom) | `RC02-P2-08` (+12) → ~764 LOC. |
| `v2/crates/sim-combat/src/compiler/build_finalize.rs` | **746** (34 headroom) | `RC02-P2-06` (+2) + `RC02-P3-09` (-4) → ~744 LOC. |
| `v2/crates/sim-rules/src/dao/side_tree.rs` | **736** (44 headroom) | `RC02-P1-06` (+10) + `RC02-P2-10` (+3) → ~749 LOC. |
| `v2/crates/sim-rules/src/character/stat_sheet.rs` | **716** (64 headroom) | `RC02-P0-05` (+12) + `RC02-P3-03` (+15) → ~743 LOC. |

---

## P0 Root Causes

### RC02-P0-01: Out-of-scope `def` pasted into `DaoWayCatalog::from_game_data_unchecked` (Hard `E0425` Compile Error)
- **Merged Raw Findings (2):** `R4_N03 P0-1` (primary), `R4_H03 P0-01` (duplicate).
- **Location:** `v2/crates/sim-rules/src/dao/way.rs:309-337` (faulting line `way.rs:321`).
- **Root Cause & Verification:** Wave 10 added `req_elems` extraction in `WayGraph::from_def` (`way.rs:111-139`) and accidentally pasted the identical 29-line block into `DaoWayCatalog::from_game_data_unchecked` immediately after the `for (_, wid, def) in gd.dao_ways.iter()` loop closed at line `307` and `way_ids.sort();` at line `308`. Line `321` (`match def.req.get(key)`) fails compilation with `E0425` (`def` out of scope), blocking `sim-rules` and every dependent crate in the workspace; `req_elems` is also unused by `DaoWayCatalog`.
- **Root-Cause Fix Spec:**
  1. Delete lines `309-337` (and trailing blank line `338`) in `v2/crates/sim-rules/src/dao/way.rs`.
  2. File drops from 772 to 743 LOC.
  3. **Verify:** `cargo check -p sim-rules` compiles cleanly.

### RC02-P0-02: Wave 10 `EquipConfig::default()` breaks `rules_core_tests` + `rules_core_tests.rs` exceeds 780 LOC cap (813 LOC)
- **Merged Raw Findings (2):** `R4_N04 P0-1` (primary), `R4_C02 P3-01` (merged — `rules_core_tests.rs` 813 LOC ceiling breach).
- **Location:** `v2/crates/sim-rules/src/items/slots.rs:172-173`, `v2/crates/sim-rules/tests/rules_core_tests.rs:449-464` (813 LOC).
- **Root Cause & Verification:** Wave 10 aligned `EquipConfig::default()` with live `assets/data/items_artifacts.json` (`extra_slots_by_realm: vec![2, 3, 4, 5, 6]`, `artifact_slot_sense_step: 78.75`), replacing the old `[0, 1, 2, 3, 4]` default. `rules_core_tests::linh_can_traits_beasts_and_items_sets_slots` (`rules_core_tests.rs:449-464`) constructs `PersonRecord::default()` (`realm_index = 0`), `EquipConfig::default()`, and 2 extra items (`x1` with `artifact_slots: 5`, `x2`), then asserts `assert_eq!(ctrl.limit, 0); assert_eq!(ctrl.unslotted.len(), 2);`. Under the new default, `ctrl.limit == 2` and `ctrl.unslotted.len() == 0`, guaranteeing a test panic on `cargo test -p sim-rules`. Simultaneously, `rules_core_tests.rs` sits at 813 LOC (33 lines over the 780 LOC cap).
- **Root-Cause Fix Spec:**
  1. Keep live-aligned `EquipConfig::default()` (`[2, 3, 4, 5, 6]`, `78.75` — see also `RC02-P2-01` for `slot_roles["armour"]`).
  2. Update the extra-slot non-self-granting test in `rules_core_tests.rs:449-464` to equip **3** extra items (`x1` carrying `artifact_slots: 5`, `x2`, `x3`) with `EquipConfig::default()` and assert `ctrl.limit == 2` and `ctrl.unslotted == vec!["x3"]` (still proving `x1` cannot self-grant extra slots; optionally add a second assertion with `extra_slots_by_realm: vec![0, 1, 2, 3, 4]` asserting `limit == 0`).
  3. Split `v2/crates/sim-rules/tests/rules_core_tests.rs` (813 LOC) into `tests/rules_core_tests.rs` (character, traits, beasts, items/sets/slots, ~470 LOC) and `tests/rules_crafting_tests.rs` (cultivation, alchemy, refinery, talismans, formations, herbs, interaction rules, ~360 LOC).
  4. **Verify:** `cargo test -p sim-rules` passes 100%, and every test file under `v2/crates/sim-rules/tests/` is `<= 780` LOC.

### RC02-P0-03: Wave 10 RSS diet introduced `clippy::needless_borrow` (`-D warnings` CI blocker) in `library_load.rs`
- **Merged Raw Findings (1):** `R4_N05 P1-1` (promoted P1→P0 because workspace CI runs `cargo clippy -- -D warnings`, making this a deterministic CI gate failure).
- **Location:** `v2/crates/sim-combat/src/compiler/library_load.rs:43, 107` (callee `raw_art.rs:20`).
- **Root Cause & Verification:** Wave 10 replaced `let event_alias = lib.event_alias.clone();` with `let event_alias = &lib.event_alias;` (`library_load.rs:43`, type `&OrdMap<String, EventId>`). Line `107` still passes `&event_alias` (`&&OrdMap<String, EventId>`) into `compile_raw_effect(k, &event_alias, ev, None)`, triggering default-warn `clippy::needless_borrow` under `-D warnings`.
- **Root-Cause Fix Spec:**
  1. Change `v2/crates/sim-combat/src/compiler/library_load.rs:107` from `&event_alias` to `event_alias`.
  2. **Verify:** `cargo clippy -p sim-combat --all-targets -- -D warnings` passes with 0 warnings.

### RC02-P0-04: `DialogueOverlays` (and `prose_composer`) Unwired at Boot + EN-into-`zh_CN` Merge Corrupts 479 Cast Voices (945 Lines) + Overlay Metadata (`address_mode`, `default_tokens`, `fallback_empty`) Dropped
- **Merged Raw Findings (6):** `R4_N04 P0-2` (primary — 0 callers of `DialogueOverlays::load`/`load_and_install_dialogue_overlays` and `prose_composer` overlay loading), `R4_N04 P0-3` (merged — EN-into-`zh_CN` Sino-English corruption), `R4_H04 P1-1` (dup — 945 `{vocative_lead}` EN lines rendered with ZH `address_table` & `Lang::Zh`), `R4_N04 P2-5` (merged — `bilingual_overlay.rs` drops `address_mode`, `default_tokens`, `fallback_empty` & `bilingual_address.rs` guesses vocative mode per row), `R4_H04 P2-10` (merged — `bilingual.rs` hardcodes EN `fallback_empty` & skips `en_PSEUDO`), `R4_H04 P3-6` (merged — `tier2::merge_dialogue_overlay_doc` deduplicates empty `id: ""` entries).
- **Locations:**
  - `v2/crates/sim-rules/src/text/bilingual_overlay.rs:29-148`
  - `v2/crates/sim-rules/src/text/bilingual.rs:194-209`
  - `v2/crates/sim-rules/src/text/bilingual_address.rs:103-188`
  - `v2/crates/sim-rules/src/text/tier2.rs:347-432`
  - Paired caller wiring (RC_05 Handoff): `v2/crates/sim-session/src/host.rs:120-127, 168-190` + WASM init + `sim-story/src/data_cache.rs:63-89`.
- **Root Cause & Verification:**
  1. **Zero boot wiring:** Across all non-test `.rs` files in `v2/crates/`, `DialogueOverlays::load`, `install_dialogue_overlays`, and `load_and_install_dialogue_overlays` have **0 callers**. `SimHost::load_game_data_dir` never loads `l10n/{en,zh_CN}/npc_dialogue_lines.json` or `l10n/{en,vi}/prose_composer.json`, so `CachedStoryData.dialogue_overlays` remains `{ en: None, zh_cn: None }`: 100% of EN interactions degrade to generic stubs and 0% of `zh_CN` dialogue ever renders.
  2. **Sino-English merge corruption:** Live `assets/data/l10n/zh_CN/npc_dialogue_lines.json` has `address_mode: "relational"` and partial coverage (`person_lines` 90/569, `world_flag_lines` 136/346, `bond_lines` 66/200, `regional_rumours` 80/254). `bilingual_overlay.rs:43-48, 62-68` merges 479 EN-only `person_lines` (945 `{vocative_lead}` + 1 `{vocative}`), 210 EN `world_flag_lines`, and 134 EN `bond_lines` into `zh_cn`, then `bilingual.rs:203-206` renders them with `Lang::Zh` + ZH `address_table`, producing broken Sino-English (`"道友, don't just stand there..."`, `"since 故人 departed... up to 此处..."`) and suppressing native ZH tier-4 `lines` fallback.
  3. **Dropped overlay metadata & `en_PSEUDO` bypass:** `dialogue_table_from_doc` (`bilingual_overlay.rs:94-148`) discards `address_mode`, `default_tokens`, and `fallback_empty` (all present in live `en` and `zh_CN` JSON). `bilingual_address.rs:136` guesses `vocative_mode` from `entry.keys().any(|k| k.starts_with("vocative"))`, leaking Vietnamese `row_defaults` (`"đạo hữu"`, `"tại hạ"`) into English if a row omits `vocative*`. `bilingual.rs:196` hardcodes `"{npc} gives a quiet nod."`, and lines `201-209` ignore `locale == PSEUDO_LOCALE` (`"en_PSEUDO"`).
  4. **Empty-ID dedup bug:** `tier2.rs:406` deduplicates `Some("")` in `merge_dialogue_overlay_doc`, diverging from v1 `loc.gd:488`.
- **Root-Cause Fix Spec:**
  1. **Stop prose-level EN→`zh_CN` merging in `DialogueOverlays`:** In `bilingual_overlay.rs::DialogueOverlays::{load, from_overlays}`, store `zh_cn` parsed directly from `zh_doc` **without** merging EN `person_lines`/`world_flag_lines`/`bond_lines`/`regional_rumours`/`lines` into it (only inherit `tone_by_trait` if missing).
  2. **Per-request locale-pure fallback in `bilingual.rs:194-209`:** When `locale.starts_with("zh")`, render against `dl_zh` with `Lang::Zh`; if `dl_zh` has no authored match (or only hits a lower tier while a cast-specific `person_lines` exists only in `en` — choose consistent policy: try `zh_cn` tier 1–3, else try `en` tier 1–3 with `Lang::En`, else `zh_cn` tier 4 with `Lang::Zh`, else `text_en`), ALWAYS pair each template with its own table's `address_table` and `Lang`. Never interpolate an EN template through `Lang::Zh` or ZH `address_table`.
  3. **Preserve overlay metadata:** Add a lightweight `DialogueOverlayMeta` (or extend `DialogueOverlays` with `en_meta`/`zh_meta` so `sim_data::NpcDialogueLinesDef` stays lean, OR add `address_mode`, `default_tokens`, `fallback_empty` fields to `NpcDialogueLinesDef`) parsed in `bilingual_overlay.rs:94-148`. Pass `address_mode` into `resolve_address_forms` (`bilingual_address.rs:136`: `vocative_mode = address_mode == "vocative_en" || (address_mode.is_empty() && entry.keys().any(...))`) and read `default_tokens` / `fallback_empty` before `Lang` fallbacks in `bilingual.rs:196, 290-330`.
  4. **Support `en_PSEUDO`:** In `bilingual.rs:201-209`, if `locale == PSEUDO_LOCALE`, return `pseudo_transform(&text_en, DEFAULT_PSEUDO_EXPANSION_PCT)`.
  5. **Fix `tier2.rs:406`:** Change `id.is_some_and(...)` to `id.filter(|s| !s.is_empty()).is_some_and(...)` so `merge_dialogue_overlay_doc` matches `loc.gd:488` for callers using it directly.
  6. **Paired Boot Wiring (RC_05 Handoff):** Call `sim_story::data_cache::load_and_install_dialogue_overlays(&source)` inside `SimHost::load_game_data_dir` (`sim-session/src/host.rs:122`) and WASM asset-bundle init, and load `l10n/{en,vi}/prose_composer.json` onto host state for `ProseComposer::render_event`.
  7. **Verify:** Add integration tests verifying `en`, `zh_CN` (both ZH-translated cast key and EN-only cast key like `han_tu_nguu` — zero Chinese characters in EN-fallback output!), and `en_PSEUDO` (`««...»»`).

### RC02-P0-05: Item Side-Tree Combat Modifiers (`ModKind::Item`) Silently Dropped From Combat Compilation
- **Merged Raw Findings (1):** `R4_C02 P0-04` (verified against `dao_do_side_trees.json`, `stat_sheet.rs`, `stat_sheet_phases.rs`, `fight_compile.rs`, `fight_companions.rs`, and v1 `side_tree.gd:943` + `stat_sheet.gd:809` + `fighter_compiler.gd:875`).
- **Locations:**
  - `v2/crates/sim-rules/src/character/stat_sheet.rs:26-49, 286-330, 588-599`
  - `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:436, 502`
  - Paired callers (RC_05): `v2/crates/sim-session/src/views/fight_companions.rs:480`, `v2/crates/sim-session/src/views/fight_compile.rs:299, 424-444`.
- **Root Cause & Verification:** Live `assets/data/dao_do_side_trees.json` item side-tree templates (`item_blade`, `item_defence`, `item_vessel`) grant **17 `CHARACTER_MODS.passive` combat stats** (`attack_pct`, `crit_chance_pct`, `crit_damage_pct`, `art_speed_pct`, `art_cost_pct`, `pierce_pct`, `accuracy_pct`, `linh_luc_on_crit_pct`, `block_rating`, `healing_pct`, `health_regen_inc_pct`, `soul_res_pct`, `status_resist_pct`, `basic_speed_pct`, `linh_luc_regen_inc_pct`). In both v1 (`side_tree.gd:943`) and v2 (`fight_companions.rs:480`), item side-tree mods are tagged `ModKind::Item` so their `than_thuc_pct` does not create a slot-limit feedback loop with `total_except_kind("than_thuc_pct", ModKind::Item)`. However, `fight_compile.rs:424` calls `sheet.export_non_item_combat_lines(&combat_keys)` and line `429` filters `m.kind != ModKind::Item` (intended to avoid double-counting raw worn artifact affixes that `sim-combat` reads from `combat_items.json`), and lines `538-555` only re-export raw `it.affixes` — **silently dropping all 17 item side-tree combat stats from every fight!** (Only non-`combat_keys` stats read via `sheet.total(...)` like `artifact_power_pct`/`defense_pct`/`ward_efficiency_pct` survive.)
- **Root-Cause Fix Spec:**
  1. In `v2/crates/sim-rules/src/character/stat_sheet.rs:26-49`, add `ModKind::ItemSideTree` (a dedicated provenance variant distinct from `ModKind::Item`).
  2. In `stat_sheet.rs`:
     - Keep `ModKind::ItemSideTree` **included** in `export_non_item_combat_lines` (`num_sums_no_item` and `total_except_kind(..., ModKind::Item)`), AND in combat-mode scoped lines (`stat_sheet.rs:288`: only skip `m.kind == ModKind::Item`, NOT `ModKind::ItemSideTree`).
     - In `stat_sheet_phases.rs:436`, `apply_phase7_items` already computes `non_item_tt_pct` **before** inserting `ctx.side_tree_item_mods` at line `502` (so Phase 7 slot control never loops); for any post-Phase-7 `than_thuc_pct` exclusion check, provide or document `total_except_kinds` excluding both `Item` and `ItemSideTree` for slot-limit callers.
  3. **Paired Caller Fix (RC_05):** In `sim-session/src/views/fight_companions.rs:480`, tag `item_ranks` with `ModKind::ItemSideTree` instead of `ModKind::Item`. `fight_compile.rs:424-444` then exports all 17 item side-tree combat stats automatically (both unscoped and scoped) with zero double-counting of raw worn artifact affixes.
  4. **Verify:** Add a `sim-rules` unit test asserting `export_non_item_combat_lines` preserves `ModKind::ItemSideTree` `attack_pct`/`crit_chance_pct` while still excluding `ModKind::Item` raw affixes, and a `sim-session` combat-compile test confirming an `item_blade` side-tree rank appears in compiled `d["modifiers"]`.

---

## P1 Root Causes

### RC02-P1-01: Tribulation Sanctuary Attenuation Floors `1.0` Instead of Wave `m_eff`, Defaults Floor to `0.0`, Risks Double-Attenuation, and `tribulation_rules.rs` Omits Sanctuary Config Knobs (+ `tribulation.rs` 780/780 LOC Split)
- **Merged Raw Findings (5):** `R4_N05 P1-2` (primary), `R4_H05 P1-1` (dup), `R4_C02 P0-01` (dup; downgraded P0→P1 solely because live `sim-session/src/actions/turn_cult_trib.rs:198-205` currently passes `sanctuary_prep_mult = 1.0`, making it latent in live play until RC_05 wires sanctuary prep), `R4_N05 P3-4` (merged — `tribulation.rs` at 780/780 LOC), `R4_H05 P3-6` (merged — 780 LOC + explicit `bonus_rest_pulses` contract).
- **Locations:** `v2/crates/sim-combat/src/tribulation.rs:83-110, 391-415, 624-637, 751` (780/780 LOC); `v2/crates/sim-combat/src/tribulation_rules.rs:16-35, 384-470`.
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/tribulation/tribulation_runner.gd:199-203`, `tribulation_rules.gd:206-277`, and live `assets/data/tribulation_rules.json` (`"sanctuary_rest_pulse_scale": 10.0`, `"sanctuary_m_eff_floor": 0.5`):
  ```gdscript
  var m_eff: float = float(mult_info.m_eff)
  if sanctuary_prep_mult > 1.0 + TribulationRules.EPS:
      m_eff = maxf(sanctuary_m_eff_floor, m_eff / sanctuary_prep_mult)
  ```
- **Root Cause & Verification:**
  1. `tribulation.rs:624-634` computes `scale = apply_sanctuary_m_eff(1.0, params.sanctuary_prep_mult, params.sanctuary_m_eff_floor)` and multiplies `bp.n_body *= scale; bp.n_qi *= scale`. Flooring `1.0 / mult` instead of `m_eff / mult` breaks every wave where `m_eff != 1.0`: e.g. Wave 3 (`m_eff = 3.375, mult = 2.5, floor = 0.5`) yields `1.6875` instead of v1 `1.35` (**+25% boss HP/Qi**); Wave 1 (`m_eff = 0.8, mult = 2.0, floor = 0.5`) yields `0.40` instead of v1 `0.50` (**-20% below floor**).
  2. `TribulationRunParams::default()` (`tribulation.rs:415`) defaults `sanctuary_m_eff_floor: 0.0` instead of `0.5`.
  3. Callers that pre-compile bosses via `effective_pool_mult_with_sanctuary` AND populate `params.sanctuary_prep_mult > 1.0` suffer double attenuation (`1 / mult^2`).
  4. `TribulationStepConfig` / `parse_step` (`tribulation_rules.rs:16-35, 384-470`) omit `sanctuary_rest_pulse_scale` (`10.0`), `sanctuary_m_eff_floor` (`0.5`), and a `sanctuary_bonus_rest_pulses(sanctuary_prep_mult, scale)` helper (`floor((max(1.0, s) - 1.0) * scale + 1e-9)`).
  5. `tribulation.rs` sits at **780/780 LOC** (0 headroom).
- **Root-Cause Fix Spec:**
  1. **First split `tribulation.rs` (LOC compliance):** Extract `TalismanUsage`, `TalismanSettleInput`, `TalismanSettlePlan`, `TalismanDeductItem`, `settle_talismans`, `keep_chance`, `roll_keep` into sibling `v2/crates/sim-combat/src/tribulation_settle.rs` (~240 LOC) and `pub use crate::tribulation_settle::*;` from `tribulation.rs` (plus declare `pub mod tribulation_settle;` in `lib.rs`). `tribulation.rs` drops from 780 to ~540 LOC.
  2. **Fix `tribulation_rules.rs`:** Add `pub sanctuary_rest_pulse_scale: f64` (default `10.0`) and `pub sanctuary_m_eff_floor: f64` (default `0.5`) to `TribulationStepConfig`, parse both from `gd.tribulation_rules.config` in `parse_step`, and export `pub fn sanctuary_bonus_rest_pulses(sanctuary_prep_mult: f64, scale: f64) -> usize`.
  3. **Fix `tribulation.rs`:**
     - Set `TribulationRunParams::default().sanctuary_m_eff_floor = 0.5`.
     - Document explicitly that `params.rest_pulses` is the un-boosted step base (`step.rest_pulses`) and `params.bonus_rest_pulses` is added once (`rest_pulses.saturating_add(bonus_rest_pulses)`).
     - Add `pub raw_m_eff: Option<f64>` and `pub sanctuary_already_applied: bool` (defaulting to `None` / `false`) to `TribulationBossWave` (or add a builder constructor preserving existing fields). When `!bw.sanctuary_already_applied && params.sanctuary_prep_mult > 1.0 + 1e-9`, compute exact ratio:
       ```rust
       let raw = bw.raw_m_eff.filter(|&m| m > 1e-9).unwrap_or(1.0);
       let att = apply_sanctuary_m_eff(raw, params.sanctuary_prep_mult, params.sanctuary_m_eff_floor);
       let scale = att / raw;
       ```
       and when `bw.sanctuary_already_applied` is `true`, skip post-scaling altogether.
  4. **Verify:** Add unit tests covering Wave 1 (`m_eff=0.8, mult=2.0, floor=0.5 → 0.5`), Wave 3 (`m_eff=3.375, mult=2.5, floor=0.5 → 1.35`), and pre-attenuated waves (`sanctuary_already_applied: true` → zero double-scaling).

### RC02-P1-02: Tribulation Multi-Wave Talisman & Phù Bảo Accounting Bugs (Shared-Template Stock Duplication, Stale `unarmed_reason`, Missing `legacy_spent_stock`)
- **Merged Raw Findings (4):** `R4_C02 P0-02` (primary — shared-template stock duplication; downgraded P0→P1 as v1-inherited in `tribulation_runner.gd:716-727, 812-835` and contingent on slotting two arts sharing one template), `R4_N05 P2-3` (merged — stale `phu_bao.unarmed_reason`), `R4_H05 P2-4` (dup — stale `unarmed_reason`), `R4_N05 P2-4` (merged — missing legacy `spent_stock` on `TribulationRunResult`).
- **Location:** `v2/crates/sim-combat/src/tribulation.rs:425-445, 482-490, 542-555, 584-592, 646-696` (after `RC02-P1-01` split).
- **v1 Oracle Proof:** `tribulation_runner.gd:732-741` updates `clone.phu_bao["unarmed_reason"]` to `"Out of charges"` or `"Safety Latch SAFE"`; `tribulation_runner.gd:261, 868-891` accumulates `spent_total[aid] += take` for legacy non-`is_talisman` arts; `tribulation_runner.gd:716-727` shares the per-`aid` `run_remaining` shadowing bug when two slotted arts share `tpl`.
- **Root Cause & Verification:**
  1. Wave prep (`tribulation.rs:549-555`) prefers `run_remaining.get(aid)` over `stock.get(tpl)`, and spend (`657-664`) decrements only `run_remaining[&u.art_id]` and `stock[tpl]` without updating sibling `run_remaining` entries sharing `tpl` — allowing two slotted arts with the same template `tpl` to fire up to `2 * S` times from stock `S`.
  2. Wave clone (`584-592`) leaves `wave_player.phu_bao.unarmed_reason` stale when `run_pb_charges` hits `0` on Wave 2+.
  3. Step 3 (`681-696`) decrements legacy `stock` in-place without returning `legacy_spent_stock` on `TribulationRunResult`, preventing callers from feeding exact `TalismanSettleInput.legacy_stock` to `settle_talismans`.
- **Root-Cause Fix Spec:**
  1. In wave prep (`tribulation.rs:549-555`), compute `rem = match (run_remaining.get(aid), stock.get(tpl)) { (Some(&r), Some(&s)) => r.min(s), (Some(&r), None) => r, (None, Some(&s)) => s, (None, None) => art.base.talisman_stock }.max(0);`. On spend (`657-664`), after decrementing `stock[tpl]` to `new_s`, clamp every entry in `run_remaining` whose slotted art maps to `tpl` via `*rr = (*rr).min(new_s)`.
  2. Inside `if wave_player.phu_bao.present` (`584-592`), set `wave_player.phu_bao.unarmed_reason` to `"Out of charges"` if `run_pb_charges <= 0` else `"Safety Latch SAFE"` if `!params.pb_armed`.
  3. Add `pub legacy_spent_stock: OrdMap<String, i32>` to `TribulationRunResult` and accumulate `take` inside Step 3 (`681-696`).

### RC02-P1-03: `StatSheet` Phase 7 Ignores `SheetContext::equipped_ids` Fallback to `person.equipped`
- **Merged Raw Findings (1):** `R4_N03 P1-1`.
- **Location:** `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:439-451` (documented contract: `stat_sheet.rs:129-130`); live cross-crate fallout in `v2/crates/sim-world/src/build_gen/generator.rs:130-137, 177-184`.
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/character/stat_sheet.gd:672, 729` always reads `c.equipped`.
- **Root Cause & Verification:** `SheetContext::equipped_ids` promises `/// Explicitly equipped item IDs (falls back to person.equipped when empty).` However, `apply_phase7_items` passes `ctx.equipped_ids` straight into `items::controlled_linear` without falling back to `items::extract_equipped_ids(person)`. Callers like `sim-world::build_gen::generator::{generate_npc_build, refresh_power_impl}` pass `equipped_ids: &[]`, causing **0 worn artifacts and 0 set bonuses** to apply to NPC `StatSheet`s and cached `person.power`.
- **Root-Cause Fix Spec:**
  1. In `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:439`, before calling `items::controlled_linear`:
     ```rust
     let fallback_ids;
     let equipped_ids: &[String] = if ctx.equipped_ids.is_empty() {
         fallback_ids = items::extract_equipped_ids(person);
         &fallback_ids
     } else {
         ctx.equipped_ids
     };
     ```
     and pass `equipped_ids` to `items::controlled_linear`.
  2. **Verify:** Add unit test building `StatSheet` with `ctx.items = &[worn_art]` and `ctx.equipped_ids = &[]` while `person.equipped = Some(json!([worn_art.id]))`, asserting worn artifact stats and set bonuses apply.

### RC02-P1-04: `character/beasts.rs` & `StatSheet` Phase 8: Unwired Mount Injury Filter, Inverted `!b.hatched` Gate, and `advance_tu_vi` Maturation/Level Sync
- **Merged Raw Findings (3):** `R4_N04 P1-2` (primary — unwired `mount_mod_with_injuries` + inverted `!b.hatched`), `R4_N03 P1-2` (dup — `StatSheet` Phase 8 ignores mount injuries), `R4_H04 P2-9` (dup — `mount_mod` bypasses injuries + `advance_tu_vi` omits `mount_unlocked`/`level` sync).
- **Locations:**
  - `v2/crates/sim-rules/src/character/beasts.rs:97-170, 273-295`
  - `v2/crates/sim-rules/src/character/stat_sheet.rs:126-165`
  - `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:514-522`
  - `v2/crates/sim-rules/tests/rules_core_tests.rs:406-416`
  - Paired callers (RC_05 Handoff): `sim-session/src/views/character_sheet.rs:64`, `sim-session/src/views/fight_companions.rs:70`.
- **v1 Oracle Proof:**
  - `beast_keeper.gd:1353-1354`: `best_mount` excludes `injured_seasons > 0` and **never checks `hatched`**.
  - `beast_keeper.gd:2032`: worldgen companions spawn with `"hatched": false`; wild-tamed beasts omit `hatched`; `hatched: true` is ONLY a marker for egg-hatched juveniles in `sync_mount_maturation` (`beast_keeper.gd:124`). Eggs live in `items` (`kind == "beast_egg"`), never in `people`.
  - `beast_keeper.gd:165-171`: `apply_beast_tu_vi` updates `level` via `Ladder.stage_first_level` and returns `mount_unlocked` via `sync_mount_maturation`.
- **Root Cause & Verification:**
  1. `mount_mod_with_injuries` (`beasts.rs:108`) has **0 non-test callers**; `stat_sheet_phases.rs:515` calls `mount_mod` (passing empty `&OrdMap::new()`), so injured mounts still grant full `travel_speed_pct`.
  2. `beasts.rs:117` (`!b.hatched`) and `beasts.rs:160` (`b.hatched`) — mirrored by `fight_companions.rs:70` (`!b.hatched.unwrap_or(true)`) — silently disqualify every v1-imported worldgen beast (`hatched: Some(false)`) from mount speed and combat deployment!
- **Root-Cause Fix Spec:**
  1. Add `pub injured_seasons: i64` (default `0`) to `BeastRecordView` (and/or `pub beast_injured_seasons: Option<&'a OrdMap<String, i64>>` on `SheetContext`). Inside `mount_mod_with_injuries`, skip when `b.injured_seasons > 0 || injured_seasons.get(&b.id).copied().unwrap_or(0) > 0`.
  2. Remove the `!b.hatched` exclusion in `mount_mod_with_injuries` (`beasts.rs:117`) and `active_companions` (`beasts.rs:160`) — living `people` beast records are never unhatched eggs.
  3. Update `rules_core_tests.rs:406-416` to test `injured_seasons: 2` (or `alive: false`) instead of `hatched: false` as the disqualified mount.
  4. Extend `BeastTuViResult` with `pub new_level: Option<i64>` and `pub mount_unlocked: bool` matching `beast_keeper.gd:124-171` (checking `b.hatched` + `family.mount_unlock` on stage promotion).
  5. **Paired Caller Fix (RC_05):** Populate `injured_seasons` in `character_sheet.rs:50-72` (removing `!b.hatched` filtering in `fight_companions.rs:70`).

### RC02-P1-05: `beasts::parse_one_colony` Resurrects Live `"count": 0` Insect Colonies to `population: 1`
- **Merged Raw Findings (1):** `R4_H04 P1-5`.
- **Location:** `v2/crates/sim-rules/src/character/beasts.rs:352-358` (consumed by `insect_colony_mods` at `beasts.rs:257`).
- **Root Cause & Verification:** `let min_count = i64::from(map.contains_key("count") || !map.contains_key("population"));` followed by `.unwrap_or(1).clamp(min_count, i64::from(u32::MAX))` forces a lower bound of `1` whenever the live schema key `"count"` exists! A wiped/culled colony storing `"count": 0` is resurrected to `population: 1`, passing `col.population > 0` in `insect_colony_mods` and continuing to grant active bonuses.
- **Root-Cause Fix Spec:**
  1. Replace lines `352-358` with:
     ```rust
     population: int("count", "population")
         .unwrap_or(1)
         .clamp(0, i64::from(u32::MAX)) as u32,
     ```
  2. **Verify:** Add unit test asserting `{"id":"c0","count":0,"mode":"maintain","stat_bonuses":{"stealth":3.0}}` parses with `population == 0` and emits 0 mods from `insect_colony_mods`.

### RC02-P1-06: `dao::side_tree::resolve_item_template_id` Omits `gd.named_items` Fallback for `base`/`family` (Misrouting 743/754 Named Artifacts to `"item_vessel"`) + `resolve_tech_template_id` Short-Circuit
- **Merged Raw Findings (2):** `R4_N03 P1-3` (primary), `R4_H03 P3-4` (merged — `resolve_item_template_id` + `resolve_tech_template_id` `.or_else` short-circuit; caller `side_tree_template: None` noted in RC_05 Handoffs).
- **Location:** `v2/crates/sim-rules/src/dao/side_tree.rs:146-156, 190-237`.
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/dao_do/side_tree.gd:82-99` resolves `named_def = gd.named_item(named_id)` and falls back `base_id = item.get("base", named_def.get("base", ""))` and `fam = item.get("family", named_def.get("family", ""))`. In live `assets/data/items_named.json`, **743 of 754** named artifacts are absent from `dao_do_side_trees.json:item_bindings` and rely on `base`/`family`.
- **Root Cause & Verification:** `resolve_item_template_id` (`side_tree.rs:206-232`) never consults `gd.named_items.get_by_key(named_id)`, so any named artifact instance whose `ItemRecord` leaves `base`/`family` empty silently falls through to `"item_vessel"` instead of `"item_blade"`/`"item_defence"`. Separately, `resolve_tech_template_id` (`side_tree.rs:150-156`) short-circuits `tech_bindings.get(&tech.key).or_else(|| tech_bindings.get(&tech.tech_id))` before checking `st.templates.contains_key(bound)`.
- **Root-Cause Fix Spec:**
  1. In `resolve_item_template_id` (`side_tree.rs:206-232`), look up `let named_def = (!named_id.is_empty()).then(|| gd.named_items.get_by_key(named_id)).flatten();` and compute:
     - `let base = if !item.base.is_empty() { item.base.as_str() } else { named_def.map_or("", |d| d.base.as_str()) };`
     - `let family = if !item.family.is_empty() { item.family.as_str() } else { named_def.map_or("", |d| d.family.as_str()) };`
     before querying `item_base_templates` and `item_family_templates`.
  2. In `resolve_tech_template_id` (`side_tree.rs:150-156`), filter `.filter(|b| st.templates.contains_key(*b))` on `tech.key` BEFORE `.or_else(|| st.tech_bindings.get(&tech.tech_id).filter(|b| st.templates.contains_key(*b)))`.
  3. **Verify:** Add unit test with a named sword (`named: Some("blade-thread-edge-sword")`, `base: ""`, `family: ""`) resolving to `"item_blade"`.

### RC02-P1-07: `text/bilingual.rs` Conflates `target_cast_key` with `spouse_cast_key` + Three `DialogueVoice` Tier/Address Parity Bugs
- **Merged Raw Findings (5):** `R4_N04 P1-1` (primary — breaks 100% of `bond_lines` for cast speakers & all 14 married-pair `person_lines`), `R4_H04 P1-6` (dup — spouse greet missing band gate + wrong `spouse_cast_key`), `R4_N04 P1-4` (merged — band gate, over-broad `try_bond`/`try_world`, incomplete `soften_senior_dao_lu`; `en_PSEUDO` also handled in `RC02-P0-04`), `R4_H04 P2-5` (dup — `try_bond`/`try_world` + `news` `!has_sub("rumour")`), `R4_H04 P2-6` (dup — `soften_senior_dao_lu` missing `speaker_looks_young` & post-pin path).
- **Locations:**
  - `v2/crates/sim-rules/src/text/bilingual.rs:95-120, 261-285, 365-435`
  - Paired caller (`sim-story`): `v2/crates/sim-story/src/interaction/dialogue_voice.rs:190-191`.
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/interaction/dialogue_voice.gd:104, 364-396, 412-498`.
- **Root Cause & Verification:**
  1. `bilingual.rs:391-393` looks up `{result}_married:{extras.target_cast_key}` instead of a dedicated `spouse_cast_key`, while `sim-story/src/interaction/dialogue_voice.rs:190` sets `target_cast_key = speaker.cast_key`! That simultaneously breaks all 14 married-pair `person_lines` AND turns `bilingual.rs:431-433` (`target == req.cast_key || target != extras.target_cast_key`) into a tautology (`true` for every target), making **200/200 `bond_lines` unreachable** for cast speakers.
  2. `allow_spouse_greet` (`bilingual.rs:365-366`) omits `&& matches!(req.band, "warm" | "friendly" | "neutral")` (`dialogue_voice.gd:104, 412`), letting hostile/cold/close NPCs speak married/widowed greets.
  3. `try_bond`/`try_world` (`bilingual.rs:416-424`) returns `(person_pick.is_none(), person_pick.is_none())` in the `else` branch — firing bond gossip and world-flag lines on refusals, `spar`, `threaten`, `trade`, etc. — and on `news` omits v1's `!has_rumour` check (`dialogue_voice.gd:464-489`).
  4. `soften_senior_dao_lu` (`bilingual.rs:261-285`): (a) omits `|| extras.speaker_looks_young` on `result == "refuse"`; (b) checks `forms.row == "senior"`, failing post-pin when `"dao_lu"` is already in `bond_ties` (v1 computes pre-`dao_lu` seniority row); (c) defaults EN vocative fallback to `"Fellow Daoist"` instead of `"Đạo hữu"` (`dialogue_voice.gd:381`).
- **Root-Cause Fix Spec:**
  1. Add `pub spouse_cast_key: &'a str` (default `""`) to `DialogueExtras` and use `extras.spouse_cast_key` at `bilingual.rs:391-393`.
  2. Guard `allow_spouse_greet` with `&& matches!(req.band, "warm" | "friendly" | "neutral")`.
  3. Change `bilingual.rs:416-425` to match `dialogue_voice.gd:462-498`: `else => (false, false)`, on `verb == "about"` require `!extras.target_cast_key.is_empty()`, and on `verb == "news"` require `rumour_sub_empty`.
  4. In `bilingual.rs:261-285`, compute `effective_bond_row` by calling `address_row` with `"dao_lu"` filtered out of `bond_ties` when `forms.row == "dao_lu"`, include `|| extras.speaker_looks_young` on `result == "refuse"`, and change `"Fellow Daoist"` fallback to `"Đạo hữu"`.
  5. **Paired Caller Fix (`sim-story`):** In `sim-story/src/interaction/dialogue_voice.rs:190-191`, populate `spouse_cast_key` from `speaker.spouse_id`'s `cast_key` and leave `target_cast_key` empty except when `verb == "about"` (subject NPC's `cast_key`).

### RC02-P1-08: `text/prose.rs` & `text/prose_overlay.rs` Parity Suite (`en_PSEUDO` Corrupted by `sanitize`, `core_from_bank` Misses `arc_stage`/Aliases/`mem_kind`, Wrong GP-Shift/Ruin/Macro Slugs, Missing Place Suffixes, Defaults & 10 Exclusion Banks)
- **Merged Raw Findings (5):** `R4_N04 P1-5` (primary — `en_PSEUDO` sanitized, `core_from_bank` misses `arc_stage`/`arc_climax`/aliases/`mem_kind`, wrong GP-shift & `non_personal_ruin_or_fall` slugs), `R4_H04 P1-4` (dup — wrong `RISE/DECLINE_GP_SHIFT_KINDS`), `R4_N04 P2-4` (merged — missing `_VI_DYNAMIC_PLACE_SUFFIXES`, `pick_directed` index shift & over-strict `rise`/`exhaustion`, `NON_ALCHEMY_CRAFT_OPENING_INDICES` on `openings.general`, missing `_MEMORY_EXCLUDED_GENERAL_OPENINGS` & `_WATER_FRAME_PARTS_EXCLUDED`), `R4_H04 P2-7` (merged — `sect_succession` wrongly caught by `impersonal_macro`, place suffixes, 9 missing exclusion banks, missing `unknown_actor` + `unknown_companion`), `R4_N04 P3-4` (dup — missing `unknown_actor`).
- **Locations:** `v2/crates/sim-rules/src/text/prose.rs:224-226, 312-402` (440 LOC), `v2/crates/sim-rules/src/text/prose_overlay.rs:52-65, 141-183, 275-295, 432-447, 594-695` (731 LOC — **requires extraction to `prose_tables.rs`** to stay `<= 780` LOC!).
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/world/prose_composer.gd:206-445, 1420-1495, 2610-2940, 4177` + live `assets/data/l10n/en/prose_composer.json` (`23` `cores_*` tables, `cores_arc_stage` keyed `"{family}.{stage}"`, `defaults` includes `unknown_actor` & `unknown_companion`).
- **Root Cause & Verification:** All 10 defects stem from incomplete porting of `prose_composer.gd` tables and guards into `prose.rs` / `prose_overlay.rs`:
  1. `prose.rs:364` calls `sanitize(&text)` unconditionally even when `is_pseudo == true`, appending `.` after `»»` (`««...»».`) and failing Formula F3 (`prose_composer.gd:4177` guards `if not is_pseudo:`).
  2. `core_from_bank` (`prose_overlay.rs:432-447`) looks up only `cores_{comp_id}[kind|outcome|default|generic]`, failing on `cores_arc_stage` (`"{family}.{stage}"`), `arc_climax` (`cores_arc_fallback`), and aliased `comp_id`s (`milestone_complete`→`cores_milestone_outcome`, `ruin_deepened`→`cores_ruin_formed`, `duel_{win,spar,lethal}`→`cores_coloc_duel`, `bond_formed`→`cores_coloc_bond`, `betrayal`→`cores_coloc_betrayal`, `trait_drift`→`cores_trait_shift`). And `prose.rs:328` ignores `mem_kind` when `kind` is empty.
  3. `RISE_GP_SHIFT_KINDS` (`prose_overlay.rs:59-64`) uses nonexistent slugs (`top6_entry`, `new_hegemon`, `hegemon_crowned`) instead of v1's `top6_enter`, `entered_top6`, `sect_promoted`, `hegemon_change`, `hegemon_changed`; `DECLINE_GP_SHIFT_KINDS` omits `exited_top6`, `sect_schism`.
  4. `non_personal_ruin_or_fall` (`prose.rs:337`) checks `"sect_fall" | "sect_shattered" | "place_ruin"` instead of `"ruin_formed" | "ruin_deepened" | "sect_shattered" | "sect_schism"` (+ decline GP shift), leaking personal-mortality codas `[11, 17]` onto ruins; `impersonal_macro` (`prose.rs:335`) uses `comp_id.starts_with("sect_")`, wrongly catching `sect_succession` (not in v1 `_IMPERSONAL_MACRO_COMP_IDS`).
  5. `localize_dynamic_place_name` (`prose.rs:383-402`) omits all 9 `_VI_DYNAMIC_PLACE_SUFFIXES` (`prose_composer.gd:346-350`).
  6. `pick_directed` (`prose_overlay.rs:649-695`) filters `pool` before `allowed_indices`, shifting original exclusion indices, and prefers `strict` over `non_opp` for `"rise"` and `war_ended(exhaustion)` (shrinking `codas.sect` from 31 to 8 lines; v1 `prose_composer.gd:1428-1434` uses `strict` ONLY for `decline` in `["top6_exit","exited_top6","sect_demoted"]`).
  7. `prose.rs:224-226` applies `NON_ALCHEMY_CRAFT_OPENING_INDICES` (`[3, 6, 11]`) to `"open" | "general_open"` instead of `"craft_open"` only, and `prose_overlay.rs` omits `_WATER_FRAME_PARTS_EXCLUDED` in `frame_lead`, the 9 v1 exclusion banks (`_DRAWN_WAR_EXCLUDED_MARTIAL_CODA_LEADS`, `_NON_DUEL_GUARDED_CODA_{INDICES,LEAD_INDICES}`, `_MEMORY_EXCLUDED_GENERAL_OPENINGS`, `_PERSONAL_EXCLUDED_{LOC_INLINE,LOC_LEAD,SECT_INLINE}_INDICES`, `_SECT_ELDERS_{INLINE,LEAD}_INDICES`), and `unknown_actor`/`unknown_companion` defaults (`prose_overlay.rs:277`).
- **Root-Cause Fix Spec:**
  1. **Split static tables first (LOC compliance):** Extract all static slug/exclusion tables into `v2/crates/sim-rules/src/text/prose_tables.rs` (~180 LOC), keeping `prose_overlay.rs` at ~650 LOC.
  2. Guard `sanitize` behind `if !is_pseudo` at `prose.rs:364`, and fall back `kind = if kind.is_empty() { mem_kind } else { kind }` at `prose.rs:328`.
  3. Add v1's `comp_id` → `cores_*` alias map and `"{family}.{stage}"` / `"default.{stage}"` lookup in `core_from_bank`.
  4. Sync `RISE_GP_SHIFT_KINDS`, `DECLINE_GP_SHIFT_KINDS`, `IMPERSONAL_MACRO_COMP_IDS` (excluding `sect_succession`), `non_personal_ruin_or_fall`, `_VI_DYNAMIC_PLACE_SUFFIXES`, `unknown_actor` + `unknown_companion` defaults, and all 10 missing exclusion banks verbatim with `prose_composer.gd:206-445`.
  5. In `pick_directed`, track original bank indices `(orig_idx, &str)` through direction filtering (using `strict` ONLY for `req_dir == "decline"` + `top6_exit`/`exited_top6`/`sect_demoted`, else `non_opp`) and intersect with `allowed_indices` by original index; scope `NON_ALCHEMY_CRAFT_OPENING_INDICES` to `"craft_open"` only.

### RC02-P1-09: `crafting/talismans.rs::plan_draw` Emits `qty: 3` Phù Bảo Items Instead of 1 Item With `charges = max_charges = 3`
- **Merged Raw Findings (2):** `R4_N04 P1-3` (primary), `R4_H04 P1-3` (duplicate).
- **Location:** `v2/crates/sim-rules/src/crafting/talismans.rs:273, 433-447`.
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/items/item_factory.gd:2086-2114` & `crafting/talismans.gd:2342`: sealing a Phù Bảo mints **1** non-stacking item (`qty: 1`) with `charges: 3, max_charges: 3`.
- **Root Cause & Verification:** `template_facts` stores `charges` (`3`) inside `yield_base` so `ink_cost_full` multiplies `unit_value * 3 * phu_bao_ink_frac` correctly, but `plan_draw` (`talismans.rs:444`) then passes `qty: facts.yield_base as u32` (`3`) and omits `"charges"`/`"max_charges"` from `output.meta` — minting 3x Phù Bảo items (9 total charges).
- **Root-Cause Fix Spec:**
  1. At `talismans.rs:433-447`, set `qty: if is_phu_bao { 1 } else { facts.yield_base as u32 }`, and when `is_phu_bao`, insert `"charges"` and `"max_charges"` (both `facts.yield_base.to_string()`) into `meta`.
  2. **Verify:** Add unit test asserting `plan_draw` with `is_phu_bao: true` outputs `qty == 1`, `meta["charges"] == "3"`, `meta["max_charges"] == "3"`, and unchanged ink cost (`7,875 / 45,000 / 270,000` LT for T2/T3/T4).

### RC02-P1-10: `crafting/refinery.rs::quote_gp_kiln_strict` Contradicts v1 Commit `64b8fa496` Fallback and Blocks Affordable Refining
- **Merged Raw Findings (3):** `R4_H04 P1-2` (primary), `R4_N04 P2-2` (dup), `R4_H04 P3-4` (merged — unused `fuel_no_gp` param + `OP_CUSTOM` `base_v as i64` vs `ceil_pos`).
- **Location:** `v2/crates/sim-rules/src/crafting/refinery.rs:159-187, 210, 347-368`; live caller `sim-session/src/actions/refining.rs:195`; test `rules_core_tests.rs:550-567`.
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/crafting/refinery.gd:626-640` (`_quote_gp_kiln`, commit `64b8fa496`) explicitly falls back to non-kiln crafting (`use_gp_kiln = false, gp_fee = 0, fuel = fuel_no_gp, grade_heat_bonus = 0`) whenever `gp_fee > 0 && purse < fuel_with_gp + gp_fee` (matching `alchemy.rs:221-246`).
- **Root Cause & Verification:** `refinery.rs:159-186` misquoted commit `64b8fa496` (which prevented silently dropping `gp_fee` while keeping discounted `fuel_with_gp`, NOT blocking non-kiln crafting!), left `fuel_no_gp` unused on the `gp_active == true` path, and hard-refused any player with `fuel_no_gp <= purse < fuel_with_gp + gp_fee`. Additionally, `required_v_struct` (`refinery.rs:210`) casts `base_v as i64` instead of `ceil_pos(base_v)`.
- **Root-Cause Fix Spec:**
  1. In `refinery.rs::quote_gp_kiln_strict` (`162-186`), match `refinery.gd:626-640` & `alchemy.rs:221-246`:
     ```rust
     let fee = gp_fee.max(0);
     let use_gp_kiln = gp_active && (fee <= 0 || purse_lt >= fuel_with_gp.saturating_add(fee));
     let fuel = if use_gp_kiln { fuel_with_gp } else { fuel_no_gp };
     let eff_fee = if use_gp_kiln { fee } else { 0 };
     let total_lt = fuel.saturating_add(eff_fee);
     KilnQuote { ok: purse_lt >= total_lt, use_gp_kiln, fuel, gp_fee: eff_fee, total_lt }
     ```
  2. Change `refinery.rs:210` `_ => base_v as i64` to `_ => ceil_pos(base_v)`.
  3. Update `rules_core_tests.rs:550-567` (moved to `rules_crafting_tests.rs` in `RC02-P0-02`) to assert BOTH: (a) when `fuel_no_gp <= purse < fuel_with_gp + gp_fee`, `plan_refine` succeeds with `use_gp_kiln == false, fee_lt == 0, fuel_cost == fuel_no_gp`, and (b) when `purse < fuel_no_gp` and `purse < fuel_with_gp + gp_fee`, `plan_refine` refuses with `"insufficient_fuel"` (never silently waiving `gp_fee` while keeping discounted fuel).

---

## P2 Root Causes

### RC02-P2-01: `items/slots.rs` v1 Parity Gaps (`slot_roles["armour"]` Missing `"body_gear"`, Per-Item `roles` / Baseless `kind`/`tags` Fallback, Duplicate `equipped_ids`, Truncation & Zero-`than_thuc_pct` Drift)
- **Merged Raw Findings (4):** `R4_N04 P2-3` (primary), `R4_H04 P2-1` (merged — duplicate `equipped_ids`), `R4_H04 P2-2` (dup — `kind`/`tags` fallback & per-item `roles`), `R4_H04 P2-3` (merged — `floori` vs `int` truncation & `than_thuc_pct <= 0.0` short-circuit).
- **Locations:** `v2/crates/sim-rules/src/items/slots.rs:139-146, 202-238, 330-415`, `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:437`. (Paired caller `fight_companions.rs:457` legacy `controlled()` → `controlled_linear()` noted in RC_05 Handoffs.)
- **v1 Oracle Proof:** `equip_slots.gd:202, 208, 215-248, 279-280, 344` + live `assets/data/items_artifacts.json` (`slot_roles.armour = ["body_gear"]`).
- **Root-Cause Fix Spec:**
  1. In `EquipConfig::default()` (`slots.rs:139-146`), include `"body_gear"` in `slot_roles["armour"]` (matching `items_artifacts.json`).
  2. In `can_equip_in_slot` (`slots.rs:202-238`), check per-item `item.extras.get("roles")` list first, else `item.base` → `cfg.base_roles`; when `cfg.base_roles` is populated and neither matches, return `false` (removing the un-v1 `kind`/`tags` fallback that lets baseless items enter base slots; keep a clean fallback only if `cfg.base_roles.is_empty()` for synthetic tests).
  3. Deduplicate `ordered_ids` (preserving first occurrence order) at the top of `controlled_linear` (`slots.rs:330`) so duplicate IDs cannot double-count `artifact_slots`/`than_thuc_pct` or consume two extra slots.
  4. Replace `gmath::floori(...)` with truncation toward zero (`as i64`) for `artifact_slots` at `slots.rs:390` & `stat_sheet_phases.rs:437`, and return `0` `sense_slots` when `(1.0 + non_item_than_thuc_pct / 100.0) <= 0.0` matching `equip_slots.gd:208, 279-280`.

### RC02-P2-02: `sim-combat` RSS Diet Gaps (`Fight` Clones `Constants`, `ranking.rs` Nested `par_iter` + Per-Rung `Box<Fight>`, 484–561 Dead `temp_mod_filt` on `EventId::Always`, Unshrunk `Profile`)
- **Merged Raw Findings (3):** `R4_H05 P2-1` (primary), `R4_N05 P2-5` (merged — 484–561 dead `Box<FilterDef>` `temp_mod_filt` allocations on `EventId::Always` `Mod` actions), `R4_N05 P3-3` (dup — `ranking.rs:584-627` nested `par_iter` & per-rung `Box<Fight>` reallocation). (Pairs with RC_05 Handoff `RC02-XFER-P1-14` for `sim-session`'s ~60 MiB env deep-clones & dead `clear_combat_env_cache`.)
- **Locations:** `v2/crates/sim-combat/src/compiler/{raw_art.rs:109, pack_art.rs:277}`, `v2/crates/sim-combat/src/ranking.rs:491-497, 527-533, 584-643`, `v2/crates/sim-combat/src/engine/mod.rs` (`Fight` struct), `v2/crates/sim-combat/src/types/profile.rs`.
- **Root Cause & Verification:**
  1. `effects/actions_core.rs:117-125` returns immediately on `e.on == EventId::Always`, so `temp_mod_filt` and `next_cost_filt` are dead on `EventId::Always` effects (561 of 615 filtered `Mod` actions in live `combat_effects.json`).
  2. `Fight` stores owned `Constants` instead of `Arc<Constants>`, so every `ranking.rs` worker/rung clones full `Constants`, and `run_panels_batch` (`ranking.rs:584-627`) nests `into_par_iter()` inside `jobs.par_iter()` while allocating a fresh `Box<Fight>` on every rung iteration.
  3. `Profile` has 0 `shrink_to_fit()` calls.
- **Root-Cause Fix Spec:**
  1. In `raw_art.rs:109` and `pack_art.rs:277`, when `out.on == EventId::Always`, set `act.temp_mod_filt = None; act.next_cost_filt = None;` before pushing `act`.
  2. Hoist `Box<Fight>` outside the `while !walk.done()` loop in `ranking.rs:584-627`, and eliminate nested rayon parallelism: parallelize outer `jobs.par_iter().map_init(...)` when `jobs.len() > 1` (running inner rungs serially on the worker's reused `Fight`), and use inner rung parallelism only when `jobs.len() == 1`.
  3. Store `Arc<Constants>` inside `Fight` (adding `Fight::new_arc(k: Arc<Constants>)` while keeping `Fight::new(k: Constants)` forwarding to `Arc::new(k)` for backwards compatibility), and add `Profile::shrink_to_fit(&mut self)` invoked at the end of `compile_build_json` / `unpack_profile_json`.

### RC02-P2-03: `sim-combat` `apply_status` Hardcodes `calc_until(false, -1)` for `clock_stop` Statuses
- **Merged Raw Findings (1):** `R4_N05 P2-1`.
- **Location:** `v2/crates/sim-combat/src/engine/statuses.rs:631-664`.
- **v1 Oracle Proof:** `my-game-oracle/native/fight_core/src/fight_engine.hpp:4777-4780` sets `stt.clock = stop_clock(target, ms(dur)); stt.until = calc_until(was_present, prev_until);`.
- **Root-Cause Fix Spec:** Return `(was_present, prev_until)` from the inner borrow scope at `statuses.rs:631-656` (before calling `self.stop_clock(...)` at line `657`) and set `stt.until = calc_until(was_present, prev_until);` at line `662`.

### RC02-P2-04: `sim-combat` `sweep_wards` Defers `EventId::ShieldBroken` Until After Zeroing All `wshields`
- **Merged Raw Findings (1):** `R4_N05 P2-2`.
- **Location:** `v2/crates/sim-combat/src/engine/hit_dot_soul.rs:42-60`.
- **v1 Oracle Proof:** `my-game-oracle/native/fight_core/src/fight_engine.hpp:4077-4090` fires `EV_SHIELD_BROKEN` immediately inside the `wshields` loop when `w.left <= 1e-9` before advancing to `wshields[i + 1]`.
- **Root-Cause Fix Spec:** Replace the mutable slice iteration at `hit_dot_soul.rs:42-60` with an indexed loop `for wi in 0..self.sides[args.dfn_idx & 1].wshields.len()` that mutates `wshields[wi]` inside a narrow block, drops the `&mut Side` borrow, and immediately calls `self.fire_event(args.dfn_idx, EventId::ShieldBroken, Context::default())` on break before advancing to `wi + 1`.

### RC02-P2-05: `sim-combat` Compiler JSON Input Hygiene (Bare `Value::as_i64()` Zeroes Float Ints + Missing `< 0` Validation on `pill.smoke_el` & `phu_bao`)
- **Merged Raw Findings (2):** `R4_N05 P2-6` (primary — 10 bare `Value::as_i64()` sites), `R4_H05 P2-3` (merged — missing `< 0` validation on `smoke_el` & `phu_bao` `dtype`/`element`/`parts` in `sim_build.rs` & `pack_profile.rs`).
- **Locations:** `v2/crates/sim-combat/src/compiler/build_compile.rs:433, 442`, `pack_profile.rs:80, 166-180, 445-448, 470, 512, 522-546`, `sim_build.rs:392-395, 426, 436-462`.
- **v1 Oracle Proof:** `pack_common.hpp:3264, 3334` coerces JSON floats (`2.0`) to int; `build_stages.rs:579-586, 620-622` already rejects `dtype < 0 || element < 0` with `Err(...)`.
- **Root-Cause Fix Spec:**
  1. Replace all 10 bare `.as_i64()` calls with `j_i64` / `.as_i64().or_else(|| .as_f64().map(|f| f as i64))`.
  2. In `sim_build.rs` (`392-395, 436-462`) and `pack_profile.rs` (`445-448, 522-546`), mirror `build_stages.rs:579-622`: return `Err(...)` when `smoke_el < 0`, `phu_bao` `dtype < 0`, non-empty unknown `element` (`el < 0`), or any `parts` entry has malformed shape / `< 0` `dtype` / non-empty unknown `element`.

### RC02-P2-06: `sim-combat` Defensive Bounds Safety (Unchecked `self.k.supp[gap]` at 6 Sites & Unguarded Config `.clamp(min, max)`)
- **Merged Raw Findings (2):** `R4_H05 P2-2` (primary — 6 unchecked `self.k.supp[gap]` sites), `R4_H05 P3-1` (merged — config `.clamp(min, max)` sites that panic if `min > max`).
- **Locations:** `v2/crates/sim-combat/src/types/constants.rs:434-436`, `engine/pulse.rs:314`, `engine/state_math.rs:112`, `engine/talismans_pb.rs:116, 165, 195, 396, 439`, `engine/defeat.rs:46`, `engine/statuses.rs:429, 479`, `ranking.rs:387`, `compiler/build_finalize.rs:397, 399`.
- **Root-Cause Fix Spec:**
  1. Add `pub fn supp_at(&self, gap: usize) -> f64 { self.supp.get(gap).copied().unwrap_or(0.0) }` on `Constants` and replace all 6 `self.k.supp[gap]` indexes with `self.k.supp_at(gap)` (preventing panic when `Constants::default()` has empty `supp`).
  2. Replace config-sourced `.clamp(lo, hi)` calls at the 9 listed sites with `gmath::clamp_f64(x, lo, hi.max(lo))` (or a local `safe_clamp(x, lo, hi)` helper) so malformed/synthetic `min > max` configs can never panic.

### RC02-P2-07: `Flesh Made Saint` (`body_as_l3`) Fires When Wearing Non-Named Crafted Artifacts (v1-Inherited Exploit)
- **Merged Raw Findings (1):** `R4_C02 P1-10` (downgraded P1→P2 because v1 `build_compiler.hpp:5014, 5657` & `build_file_compiler.gd:480, 652` share the exact same `worn_ids.empty()` check, so `sim-combat` is currently v1-exact while adding an optional flag closes the exploit with zero v1 fixture regressions).
- **Locations:** `v2/crates/sim-combat/src/compiler/build_compile.rs:542-556, 641-648`; paired caller (RC_05): `sim-session/src/views/fight_compile.rs:527-537`.
- **Root Cause & Verification:** `fight_compile.rs` emits only named items into JSON `"items"`, omitting custom-forged artifacts. `build_compile.rs` gates both `"Flesh Beats Treasure"` suppression (`542`) and the `body_as_l3` L3 floor (`641`) solely on `worn_ids.is_empty()`, violating `Flesh Made Saint`'s rule (`"Closes: You cannot equip any artifact"`).
- **Root-Cause Fix Spec:**
  1. In `build_compile.rs:541`, read `let has_worn_gear = j_bool(d, "has_worn_gear", false) || !worn_ids.is_empty();` and gate lines `542` and `641` on `!has_worn_gear` (100% backwards-compatible with all v1 JSON fixtures where `"has_worn_gear"` is absent).
  2. **Paired Caller Fix (RC_05):** Emit `"has_worn_gear": !used_ids.is_empty()` from `fight_compile.rs` (for all live controlled weapons/armor, named or custom).

### RC02-P2-08: `dao::allocator`, `dao::tree`, and `dao::tree_path` Hardcode Config/Rivals & Diverge on Deterministic Scored NPC Masteries
- **Merged Raw Findings (3):** `R4_N03 P2-1` (primary — `allocate_npc_masteries` random pick vs v1 deterministic scored selection), `R4_N03 P2-3` (merged — hardcoded `npc_builds.tree_*` & `16 <-> 17` rival table), `R4_N03 P2-2` (merged — `tree_path.rs:190` hardcodes `purity_price = 0.3`).
- **Locations:** `v2/crates/sim-rules/src/dao/allocator.rs:75-87, 578-617`, `v2/crates/sim-rules/src/dao/tree.rs:641-653`, `v2/crates/sim-rules/src/dao/tree_path.rs:190`.
- **v1 Oracle Proof:** `build_generator.gd:2045-2142` (`_allocate_masteries` + `_mastery_group_priority` + `stable_hash("npc_mastery:%s:%d:%s")`), `dao_do_tree.gd:1484, 1979-1993`, `assets/data/{dao_do_tree,dao_do_capabilities,world_generation}.json`.
- **Root-Cause Fix Spec:**
  1. In `tree_path.rs:190`, replace `let pp = 0.3_f64;` with `let pp = if ctx.gd.dao_do_tree.purity_price > 0.0 { ctx.gd.dao_do_tree.purity_price } else { 0.3 };`.
  2. In `AllocatorConfig::from_game_data` (`allocator.rs:75-87`), read `tree_kind_scores`, `tree_focus_weight`, `tree_score_jitter`, `tree_alloc_max_pops` from `gd.world_generation.config.get("npc_builds")` (falling back to current defaults), and populate `CapIncompatTable` dynamically from `gd.dao_do_capabilities` (`incompatible` + `mutually_exclusive_with`, falling back to `16 <-> 17` only when empty).
  3. Add `DaoDoGraph::rival_cap_conflict_gd(gd, cap_id, held_caps)` in `tree.rs:641-653` querying `gd.dao_do_capabilities` (with `16 <-> 17` fallback when `gd.dao_do_capabilities.is_empty()`), and use it in `plan_allocate`.
  4. Add `NpcMasteryContext` (`person_id`, `archetype`, `focus`, `has_companions`, `bonus_mastery_points`, `existing_masteries`) and a v1-exact `allocate_npc_masteries_scored(...)` implementing `build_generator.gd:2055-2142` (`min(npc_cap, budget + bonus) - existing`, group priority + `min(2.5, opened_in_cluster * 0.45)` + `0.8 * combat_stat_count`, deterministic `fnv1a_32_str("npc_mastery:{id}:{cid}:{mid}")` tie-break), keeping the old signature delegating with default context if external callers need a staged migration.

### RC02-P2-09: `dao::way_glimpse` Omits List-Form `variants`, `min_base_elements`, and `tech_kinds` Schema Parity
- **Merged Raw Findings (2):** `R4_N03 P2-4` (primary), `R4_H03 P3-6` (merged — `meets_requirement` omits `min_base_elements`/`tech_kinds`; `find_orphaned_clusters` note folded into `RC02-P3-01`).
- **Location:** `v2/crates/sim-rules/src/dao/way_glimpse.rs:77-119, 411-416`.
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/dao/dao_way.gd:1538-1595` supports both `Dictionary` and `Array` forms for `variants`/`variant`, plus `req.min_base_elements` and `req.tech_kinds`. (`WayGraph::from_def` at `way.rs:120-137` already handles both `Map` and `List`.)
- **Root-Cause Fix Spec:**
  1. In `meets_requirement` (`way_glimpse.rs:86-119`) and `root_affinity_ways::requires_held` (`way_glimpse.rs:411-416`), accept both `DataVal::Map` and `DataVal::List` (treating list elements as `(id, min_purity)`).
  2. Enforce `req.min_base_elements` via `count_base(min_purity) >= min_base`.
  3. Add optional `tech_kinds: &[String]` (via `meets_requirement_with_techs` or `WayCharState::tech_kinds`) and enforce `req.tech_kinds` when present.

### RC02-P2-10: `dao::side_tree::reconcile_orphaned_item_trees` Omits `consigned == true` Guard on Escrow Check
- **Merged Raw Findings (2):** `R4_N03 P2-5` (primary), `R4_H03 P2-04` (duplicate).
- **Location:** `v2/crates/sim-rules/src/dao/side_tree.rs:48-71, 588`. (Paired callers: `sim-session/src/views/dao_helpers.rs:95`, `fight_companions.rs:342`.)
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/dao_do/side_tree.gd:834` requires `bool(item.get("consigned", false)) and str(item.get("consignor_id", "")) == c.id`.
- **Root-Cause Fix Spec:** Add `pub consigned: bool` (default `false`) to `ItemEntryView` (`side_tree.rs:48-71`), guard `it.consigned && it.consignor_id.as_deref() == Some(owner_id)` at `side_tree.rs:588`, and populate `consigned: it.consigned.unwrap_or(false)` in `sim-session` `ItemEntryView` builders.

### RC02-P2-11: `stat_sheet_phases.rs` Tags Held Way Effects as `ModKind::Tree` / `"Đạo Đồ:"` Instead of `ModKind::Way` / `"The Way:"`
- **Merged Raw Findings (1):** `R4_H03 P2-01`.
- **Location:** `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:197-218, 551-572`, `stat_sheet.rs:150-155`.
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/character/stat_sheet.gd:575-605` tracks Tree (`"Đạo Đồ: %s"`, `KIND_TREE`), Mastery (`"Đạo Đồ Mastery: %s"`, `KIND_TREE`), and Way (`"The Way: %s"`, `KIND_WAY`) held effects separately (affects live Way effects `Nirvana` `healing_taken_pct: -30` and `Everything Carried Is Self-Made` `sheet_from`).
- **Root-Cause Fix Spec:** Add `pub way_held_effects: &'a [String]` (default `&[]`) to `SheetContext` (or store `(String, ModKind)` on `StatSheet::held_effects`), and emit `ModKind::Way` / `"The Way: {base}"` for Way-sourced static lines and `sheet_from` rows in `apply_effect_static_lines` and `apply_phase8_post_item_sheet_from`.

### RC02-P2-12: `crafting/alchemy.rs::plan_craft` Zeroes `seat_craft_divider_pts` on Fee Fallback, Ignores `alchemy_rho_bonus`, and Unclamped `tier`
- **Merged Raw Findings (2):** `R4_H04 P2-8` (primary), `R4_H04 P3-3` (merged — `recipe.tier.saturating_sub(1)` can hit `5`).
- **Location:** `v2/crates/sim-rules/src/crafting/alchemy.rs:107, 323-328, 381`.
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/crafting/alchemy.gd:71-75` + `great_projects_perks.gd:1079-1102`: `craft_divider_pts` applies whenever the `dan_lo` seat is active (`kiln.active`), independent of `use_gp_kiln` fee fallback; only `fuel_mult_gp` and `alchemy_rho_bonus` depend on `use_gp_kiln`.
- **Root-Cause Fix Spec:**
  1. Change `alchemy.rs:324` from `if q.use_gp_kiln { kiln.craft_divider_pts } else { 0.0 }` to `if kiln.active { kiln.craft_divider_pts } else { 0.0 }`.
  2. Emit `"alchemy_rho_bonus"` in `output.meta` when `q.use_gp_kiln && kiln.alchemy_rho_bonus > 0.0` so callers apply potency bonus to pill quality.
  3. Clamp `tier: recipe.tier.saturating_sub(1).min(4)` at `alchemy.rs:381` to uphold `OutputItemSpec.tier` `0..=4` invariant.

### RC02-P2-13: `crafting/formations.rs::upkeep` Silently Ignores `cap_lv` and `cap15_upkeep_mult`
- **Merged Raw Findings (1):** `R4_N04 P2-1`.
- **Location:** `v2/crates/sim-rules/src/crafting/formations.rs:94-110`.
- **Root-Cause Fix Spec:** Pass `has_cap15 = cap15_upkeep_mult > 1.0 + 1e-9` (or add an explicit `has_cap15: bool` parameter / deprecate `upkeep` in favor of `upkeep_with_gp`) so callers passing `cap_lv` and `cap15_upkeep_mult` do not silently receive zero over-cap surcharge.

### RC02-P2-14: `interaction_rules::band_rank` Maps Unknown Attitude Bands to `"neutral"` (`2`)
- **Merged Raw Findings (2):** `R4_H04 P2-4` (primary), `R4_N04 P3-3` (duplicate).
- **Location:** `v2/crates/sim-rules/src/interaction_rules/mod.rs:46-48, 178-184`.
- **v1 Oracle Proof:** `my-game-oracle/src/gameplay/interaction/interaction_rules.gd:153` returns `-1` (`BAND_ORDER.find(band)`), failing minimum-band checks. Currently `can_trade_item("typo", "neutral")` returns `true`.
- **Root-Cause Fix Spec:** Change `band_rank(band: &str) -> Option<usize>` (or add `try_band_rank` / return `i32` with `-1` if callers expect signed int; check workspace callers first) and require `matches!((try_band_rank(current_band), try_band_rank(required_band)), (Some(r), Some(req)) if r >= 2 && r >= req)` in `can_trade_item`.

### RC02-P2-15: `RootState::geom_mean_rounded` Lacks `prod <= 0.0` Guard & `character/rules.rs` Missing `add_dan_doc` / `linh_luc` Helpers
- **Merged Raw Findings (1):** `R4_H03 P2-06`.
- **Locations:** `v2/crates/sim-rules/src/dao/mod.rs:265-276`, `v2/crates/sim-rules/src/character/rules.rs`.
- **Root-Cause Fix Spec:**
  1. In `RootState::geom_mean_rounded` (`dao/mod.rs:265-276`), guard `if prod <= 0.0 { return 0.0; }` before `gmath::pow(prod, 1.0 / n)` (matching `linh_can.rs:256`).
  2. Add `add_dan_doc(person, gd, sheet, amount)` (applying `dan_doc_resist_pct` on positive gains and clamping `[0.0, dan_doc_max]` where `dan_doc_max` defaults to `100.0`, directly backing RC_05 fix `RC02-XFER-P1-03`) and `linh_luc(person, gd, sheet)` `Breakdown` helper in `character/rules.rs` matching `character_rules.gd:121`.

---

## P3 Root Causes

### RC02-P3-01: `dao` Unloaded-`GameData` Default Fallbacks & `find_orphaned_clusters` Invalid-ID Edge Case
- **Merged Raw Findings (3):** `R4_H03 P2-05` (downgraded P2→P3 because live `GameData` always loads non-zero `dao_do_side_trees`; affects only `GameData::empty()` synthetic tests), `R4_N03 P3-1` (dup — `subtree_respec_pill_cost`), `R4_N03 P3-2` (merged — `way::node_cost` & `way_glimpse::meets_requirement` defaults). *(Also includes `tree_ops.rs:451` invalid cluster ID edge case from `R4_H03 P3-6`.)*
- **Locations:** `v2/crates/sim-rules/src/dao/tree_ops.rs:410-422, 451`, `dao/way.rs:439-441`, `dao/way_glimpse.rs:78`.
- **Root-Cause Fix Spec:**
  1. `tree_ops.rs:418-419`: fall back to `DEFAULT_RESPEC_PILL_KNEE` (`12`) when `st.respec_subtree_pill_knee == 0` and `DEFAULT_RESPEC_PILL_LOG_DIV` (`6.0`) when `st.respec_subtree_pill_log_div <= 1e-6`.
  2. `tree_ops.rs:451`: treat unknown/invalid cluster IDs in `active_masteries` as orphaned (remove `valid &&` guard so invalid stale cluster keys are cleaned up).
  3. `way.rs:439-441`: return `2` when `gd.dao_constants.dao_node_cost == 0`; `way_glimpse.rs:78`: default `min_purity` to `30.0` when `gd.dao_constants.dao_req_purity_min == 0 && gd.dao_constants.raw.is_empty()`.

### RC02-P3-02: `character/traits.rs::add_mods` Labels Tiered Talent Breakdown Rows With Family Name Instead of Tier Name
- **Merged Raw Findings (1):** `R4_N03 P3-3`.
- **Location:** `v2/crates/sim-rules/src/character/traits.rs:359-360, 431-443` vs v1 `npc_traits.gd:2191-2196`.
- **Root-Cause Fix Spec:** Populate `talent_tier_names: OrdMap<String, Vec<String>>` in `TraitEffects` from `t.fields.get("tier_names_vi").or_else(|| t.fields.get("tier_names"))` during `effects_from_game_data`, and index into it in `traits::add_mods` when `tier` is `Some(ti)`.

### RC02-P3-03: `character/stat_sheet.rs` Scoped-Mod Coalescing (`q == 0` Retention) & `apply_phase3_formations` `CaveAbode.eff_level`
- **Merged Raw Findings (1):** `R4_H03 P3-5`.
- **Locations:** `v2/crates/sim-rules/src/character/stat_sheet.rs:288-296` vs `stat_sheet.gd:868-881`; `stat_sheet_phases.rs:230-280`.
- **Root-Cause Fix Spec:** Drop `q == 0` scoped entries and coalesce duplicate `(stat, scope)` keys in combat/numeric mode on `StatSheet::add_mod` (`stat_sheet.rs:288-296`), and document/accept optional `abode_eff_level` in `SheetContext` for `apply_phase3_formations`.

### RC02-P3-04: `cultivation/rules.rs` Hardcodes `stage_curve_groups` Matrix & Checks `gf < 1.0` Instead of `gf != 1.0`
- **Merged Raw Findings (2):** `R4_H03 P3-1` (`cultivation/rules.rs:423-441`), `R4_H03 P3-2` (`cultivation/rules.rs:256, 309`).
- **Root-Cause Fix Spec:** Read `stage_curve_groups` from `gd.realms` / `gd.cultivation_realms_meta` (falling back to the existing 5×4 constant matrix), and change `if gf < 1.0` to `if (gf - 1.0).abs() > 1e-9` at lines `256` and `309`.

### RC02-P3-05: `crafting/talismans.rs::plan_draw` Minor Validation & Error-Cost Inconsistencies
- **Merged Raw Findings (2):** `R4_N04 P3-1` (`talismans.rs:318, 364-384` clamps out-of-range scaled tiers instead of refusing `"invalid_tier"`), `R4_H04 P3-1` (`talismans.rs:64, 260-275, 370, 408` returns non-zero `ink_lt` on `skill_too_low`, accepts empty `template_id` on `is_phu_bao`, `tier < 0` inconsistency).
- **v1 Oracle Proof:** `talismans.gd:1367-1369` refuses `"invalid_tier"` on `< -1 || > max_tier` for scaled talismans; `alchemy.rs:335`/`refinery.rs:337`/`formations.rs:260` return `0` cost on `skill_too_low`.
- **Root-Cause Fix Spec:** Validate `input.tier` in `-1..=max_tier` for scaled non-`phu_bao` talismans (returning `"invalid_tier"`), return `0` cost on `skill_too_low` refusal (`talismans.rs:408`), reject empty `template_id` on `is_phu_bao`, and align `effective_difficulty` with `plan_draw`'s `min_realm` check.

### RC02-P3-06: `crafting/herbs.rs` & `formations.rs` Hardcoded `0.25` Seasons/Year & `CraftPlan.fee_lt` Semantics
- **Merged Raw Findings (2):** `R4_N04 P3-5` (`herbs.rs:267` hardcodes `0.25` instead of `1.0 / seasons_per_year`), `R4_H04 P3-2` (`herbs.rs:183, 259-268` dead lookup & `fee_lt` used for seed price; `formations.rs:304` `fee_lt` used for build cost).
- **Root-Cause Fix Spec:** Read `seasons_per_year` from `gd.cultivation_realms_meta.rules` (default `4.0`) in `herb_growth_years`, remove the discarded `let _ = gd.items_herbs.herbs.get_by_key(herb_id);`, and document `CraftPlan.fee_lt` (or move seed/build LT to `cost_stones` with `fee_lt = 0` if callers permit).

### RC02-P3-07: `text/bilingual_address.rs`, `bilingual.rs`, & `chronicle_prose.rs` Minor Parity Nits
- **Merged Raw Findings (3):** `R4_N04 P3-2` (`bilingual_address.rs:80-83` adds extra `listener_age > 0.0` guard on `ket_nghia_senior` vs `dialogue_voice.gd:199`), `R4_H04 P3-5` (`bilingual_address.rs:12, 108, 172` hardcoded `HIGH_REALM_INDEX = 3` & ungendered `row_defaults("dao_lu")`), `R4_H04 P3-7` (`bilingual.rs` keyed RNG salt format & `chronicle_prose.rs:103-141` unused `idx` on 4 named cycle kinds).
- **Root-Cause Fix Spec:** Remove `&& input.listener_age > 0.0` at `bilingual_address.rs:82`; look up `"nguyen_anh"` index dynamically when `gd` is available (fallback `3`); vary `row_defaults("dao_lu")` by `listener_gender`; add 3 variants per named cycle kind in `chronicle_prose.rs:103-141` (or move `idx` inside the `_ =>` arm).

### RC02-P3-08: `sim-rules` & `sim-combat` Hot-Path Owned-`String` Lookup Churn & O(N²) `have_eff` Rebuild
- **Merged Raw Findings (3):** `R4_N05 P3-1` (17 `.get(&s.to_owned())` calls in `sim-combat`, led by `Constants::intern_tag` at `types/constants.rs:444`), `R4_H05 P3-3` (`build_compile.rs:326-329` O(N²) `have_eff` rebuild inside `add_library_effect`), `R4_H03 P3-3` (`linh_can.rs`/`stat_sheet.rs` owned-`String` `OrdMap` lookups + dead `new_caps` vec in `allocator.rs:281-289`).
- **Root-Cause Fix Spec:** Pass `&str` directly to `OrdMap::get(s)` at all 17 `sim-combat` sites and in `linh_can.rs`/`stat_sheet.rs`; maintain a `have_eff_hashes: Vec<u64>` (or `BTreeSet<u64>`) field on `BuildState` instead of rebuilding it on every `add_library_effect`; remove the unused `new_caps` local in `allocator.rs:281-289`.

### RC02-P3-09: Dead Code, Dummy `let _ = (...)` Tuples, `library_load.rs` Duplication & `sd.mods.first()`, and Stale `MK_COUNT = 114` Comments
- **Merged Raw Findings (4):** `R4_N03 P3-4` (`allocator.rs:352-353` `opened_keystones_unused`, `dao/mod.rs:438-444` orphaned `extract_paren_effect`), `R4_N05 P3-2` (`build_finalize.rs:603`, `sim_build.rs:149, 274` dummy `let _ = (...)` masking unused imports), `R4_H05 P3-4` (`library_load.rs:29, 385-388` duplicate `offence_m` & `sd.mods.first()`), `R4_H05 P3-5` (`types/enums.rs:32, 307, 425` stale `MK_COUNT = 114` comments vs actual `113`).
- **Root-Cause Fix Spec:** Delete `opened_keystones_unused`, `extract_paren_effect` (verify 0 tests call it), and the 3 dummy `let _ = (...)` lines + unused imports; call `lib.offence_m` in `library_load.rs:29` and merge all `sd.mods` objects rather than `.first()`; fix `enums.rs:307, 425` comments from `114` to `113`.

---

## Cross-Crate Handoffs

All 33 standalone cross-crate bugs below were **verified against actual v2 code, live JSON, and v1 oracle** (`35` raw findings, `2` duplicates merged). None have their root cause inside `sim-rules` or `sim-combat`, so they are handed off cleanly to their owning lanes.

### Part A — Paired Caller Wiring Required Alongside RC_02 Fixes (No New Raw Count)
- **RC_05 (`sim-session`):**
  - `host.rs:120-127` + WASM init: invoke `sim_story::data_cache::load_and_install_dialogue_overlays(&source)` and load `prose_composer.json` overlays (**pairs with `RC02-P0-04`**).
  - `views/fight_companions.rs:480`: tag item side-tree mods with `ModKind::ItemSideTree` (**pairs with `RC02-P0-05`**).
  - `views/character_sheet.rs:50-72` & `views/fight_companions.rs:70`: populate `BeastRecordView::injured_seasons` and remove `!b.hatched.unwrap_or(true)` exclusion (**pairs with `RC02-P1-04`**).
  - `views/fight_companions.rs:457`: migrate legacy `items::controlled(...)` to `items::controlled_linear(...)` (**pairs with `RC02-P2-01`**).
  - `views/fight_compile.rs:527-537`: emit `"has_worn_gear": !used_ids.is_empty()` (**pairs with `RC02-P2-07`**).
  - `views/dao_helpers.rs:66, 95` & `views/fight_companions.rs:314, 342`: populate `ItemEntryView::consigned` (`RC02-P2-10`) and `TechEntryView::side_tree_template` (`RC02-P1-06`).
- **`sim-story`:**
  - `interaction/dialogue_voice.rs:190-191`: populate `DialogueExtras::spouse_cast_key` from `speaker.spouse_id`'s `cast_key` and stop setting `target_cast_key = speaker.cast_key` (**pairs with `RC02-P1-07`**).

### Part B — Standalone Handoff to `sim-world` (RC_04) (1 P0)
- **`RC02-XFER-P0-01`** (`R4_H03 P0-02`) — **`sim-world/src/build_gen/generator.rs:207-236, 302`:** `on_stage_up` / `on_breakthrough` compute `(points_total - tree_points)` treating unspent `person.tree_points` as spent, and `apply_plan_to_person` overwrites `p.tree_points = Some(points_total)`. **Fix:** Read `p.tree_points` directly as unspent and decrement by `built.plan.opened.len()`.

### Part C — Standalone Handoffs to `sim-session` (RC_05) (32 items: 1 P0, 19 P1, 7 P2, 5 P3)

#### P0 (1)
- **`RC02-XFER-P0-02`** (`R4_C02 P0-03`) — `actions/refining_talisman.rs:397-413, 522-576, 694-716`: `op_cancel_sealing_job` & `op_multi_end` never unreserve `target_item_id` or sync `sealing_job` + `extras["multi_job"]`; `op_multi_begin` overwrites active jobs and charges 0 LT/materials/skill; `op_multi_continue` desyncs both fields. **Fix:** Single `clear_sealing_job(db, pid)` helper + reject `job_in_progress` in `op_multi_begin` + charge per `talismans.gd:2207`.

#### P1 (19)
- **`RC02-XFER-P1-01`** (`R4_C02 P1-08` + dup `R4_H03 P1-06`) — `actions/turn_cult_treasures.rs:475-510`, `actions/dao.rs:598-608`: `dao_glimpse_slip` & `way_apply` skip `meets_requirement`/`way_exclusions` and reuse regular realm `slot_key` (burning the realm glimpse slot on decline).
- **`RC02-XFER-P1-02`** (`R4_H03 P1-01`) — `actions/dao.rs:497-498` vs `views/dao.rs:607-616`: `way_glimpse` drops `ManualAffinity` and uses a different `seed_key` format than UI preview & v1 `dao_way.gd:2295-2310`.
- **`RC02-XFER-P1-03`** (`R4_H03 P1-02`) — `actions/turn_cult_items.rs:394-417`, `actions/turn_cult_treasures.rs:306-312, 344-365`: purity/variant pills & treasures cap base purity without `lc.road`, omit `recompute_derived`, and skip `dan_doc_max` (`100.0`) clamp.
- **`RC02-XFER-P1-04`** (`R4_H03 P1-03`) — `actions/turn_cult_manuals.rs:12-83`: `refund_item_tree` & `reconcile_orphaned_item_trees` have 0 non-test callers; `discard_bound_artifact` leaks shared Dao Do points.
- **`RC02-XFER-P1-05`** (`R4_H03 P1-04`) — `views/fight_compile.rs:285-305`, `views/character_sheet.rs:150-195`: `SheetContext::{sect_halls, hall_defs}` have 0 live callers populating them; Phase 6 sect hall bonuses silently no-op.
- **`RC02-XFER-P1-06`** (`R4_H03 P1-05` + dup `R4_C02 P2-08`) — `actions/turn_cult_items.rs:28-115`: `build_player_sheet` omits beasts, side-trees, `at_home`, `at_sect_seat`, and sect halls (replace with shared `build_full_sheet`).
- **`RC02-XFER-P1-07`** (`R4_C02 P1-01`) — `actions/refining_talisman.rs:277-310`, `actions/turn_cult_equip.rs:150-170`: `op_attune_natal` & `unequip_item_array` never reset `natal_seasons`/`natal_base_seasons` (instant +50% natal power transfer exploit).
- **`RC02-XFER-P1-08`** (`R4_C02 P1-02`) — `actions/refining.rs:234-309, 742`: `validate_materials` allows non-materials (`herb`, `linh_thach_khoang`), skips `min_rarity` & `V_req`, and clamps odds to `98.0` instead of `95.0`.
- **`RC02-XFER-P1-09`** (`R4_C02 P1-03`) — `actions/refining_talisman.rs:241-274`: `op_reattune_masterwork_art` is free/instant/guaranteed/unrestricted and writes dead `extras["masterwork_art"]` (0 readers) instead of `it.arts`.
- **`RC02-XFER-P1-10`** (`R4_C02 P1-04`) — `actions/refining_talisman.rs:100-239`: `op_artifact_upgrade` multiplies power by `1.4x`/`1.25x` instead of recomputing from tables, appends unbounded affixes, awards XP on commission, and skips seat forge/skill gates.
- **`RC02-XFER-P1-11`** (`R4_C02 P1-05`) — `actions/refining.rs:649-695`: `op_named_forge` writes `ndef.modifiers` using `"key"` (not `"stat"`) into `it.affixes` and dead `extras["modifiers"]`, silently losing modifiers on `StatSheet` & combat.
- **`RC02-XFER-P1-12`** (`R4_C02 P1-06`) — `actions/beasts_colonies.rs:127-176`: `op_hatch_egg` calls `.as_list()` on dict `creatures_linh_trung.species` and nonexistent `creatures_linh_thu.species` (live key is dict `beast_families`), always hatching broken `"spirit_insect"` / generic `"Spirit Beast"`.
- **`RC02-XFER-P1-13`** (`R4_C02 P1-07` + uncounted `R4_H05` caller notes) — `actions/turn_cult_trib.rs:141-206`, `god_mode/ops_npc.rs:520-553`: tribulation runtime passes `setup_h=0`, leaves `TribulationRunParams` at defaults (`stock=empty, pb_armed=false, sanctuary_prep_mult=1.0, bonus_rest_pulses=0`), `ops_npc.rs` skips `draw_waves_slotted`, and `settle_talismans` has **0 non-test callers** (wire after `RC02-P1-01`/`P1-02`).
- **`RC02-XFER-P1-14`** (`R4_C02 P1-09`) — `views/fight_compile.rs:59, 105-125`, `god_mode/ops_npc.rs:475`, `soak_runner_ratings.rs:115`: `clear_combat_env_cache` has 0 callers (permanent ~60 MiB RSS residency) and 3 callers still deep-clone `get_or_compile_combat_env` instead of sharing `get_or_compile_combat_env_arc` (pairs with `RC02-P2-02`).
- **`RC02-XFER-P1-15`** (`R4_C02 P1-11`) — `actions/abode_beasts.rs:99-107`, `actions/beasts_colonies.rs:14-49, 235-263, 360-405`: unlimited free `tend_beast` loyalty, tier-blind `feed_beast_core` (`qty=0` clamped up to `1`), `op_advance_beast` wraps at `stage >= 3` skipping Great Perfection, free natal beast rebind without `bond_years` reset / `natal_peaceful_tam_ma`.
- **`RC02-XFER-P1-16`** (`R4_C02 P1-12`) — `views/fight_compile_gear.rs:304-415`: `compile_beast_build_file` omits family inference, `default_element`, `ELEM_TYPE` mapping, `BEAST_STANDALONE_STRIKES`, family combat hooks, and `injured_power_mult` (`0.70`).
- **`RC02-XFER-P1-17`** (`R4_C02 P1-13`) — `actions/economy_craft.rs:163-213`: `handle_craft` hardcodes `alchemy_success_stat=0.0` & `seat_craft_divider_pts=0.0`, ignores GP `dan_lo` kiln, and always creates pills with `quality: None`.
- **`RC02-XFER-P1-18`** (`R4_C02 P1-14`) — `actions/dao.rs:275`, `actions/dao_helpers.rs:20-34`: hardcodes `0` for `bonus_mastery_points` (0 refs in `v2/`), and `consume_respec_pills` lacks `destroyed_year` filter.
- **`RC02-XFER-P1-19`** (`R4_C02 P1-15`) — `actions/beasts_colonies.rs:495-595`: `op_formation_build` skips abode slot limits, material spend, `price_mult`, and uses hardcoded `15*lv` / `25+35*lv` / max 10 XP curve instead of `crafting_formations.json` (`40*lv` / `100` / max 9).

#### P2 (7)
- **`RC02-XFER-P2-01`** (`R4_H03 P2-02`) — `actions/turn_cult.rs:351, 378-384`: `attempt_breakthrough` hardcodes `tinh_that_pp=0.0`, `pavilion_backlash_mult=1.0`, `protector=None`.
- **`RC02-XFER-P2-02`** (`R4_H03 P2-03`) — `views/dao_helpers.rs:146-245`: `build_signals_from_person` omits v1 Slot-1 affinity signals (keystones/notables, beasts/swarms, formations/craft skills, item affixes/arts/family, body techs, `unlock_layer` gating, controlled-item overflow gating).
- **`RC02-XFER-P2-03`** (`R4_C02 P2-01`) — `views/fight_compile_extra.rs:281-289`: `diagram_level_eff` off-by-one (`skill_lv.max(1)` vs `skill_lv + 1`) and queries nonexistent Cap #15 key `"diagram_level_bonus"` (live key: `"extra_levels"`).
- **`RC02-XFER-P2-04`** (`R4_C02 P2-05`) — `views/fight_compile.rs:688`: queries wrong Cap #17 key `"max_companions"` (live key: `"max_combat_companions"`).
- **`RC02-XFER-P2-05`** (`R4_C02 P2-06`) — `actions/abode_herbs.rs:85-126, 157`: item-plot replant skips `is_seed_allowed_at_realm`; `find_usable_seed` omits `"herb"|"herb_seed"`; fallback `herb_plots` path ignores `requested_herb`.
- **`RC02-XFER-P2-06`** (`R4_C02 P2-07`) — `actions/{refining_talisman.rs:443, refining.rs:153-155, abode_beasts.rs:483}`: write-only keys `talisman_guard:<slot>`, `phu_bao_safety_latch`, `phu_bao_blind_auto_arm`, `abode_sleep_target` have 0 combat/ticker readers.
- **`RC02-XFER-P2-07`** (`R4_C02 P2-09`) — `actions/abode_beasts.rs:251-355, 425-445, 570-655`: `op_fund_building` permits unowned provinces (`!holder.is_empty() && holder != sid_s`), `op_open_abode` permits infinite abodes/water tiles, `op_take_residence` sets `abode_grade = Some(grade)` bypassing `op_raise_abode`'s fixed-residence guard.

#### P3 (5)
- **`RC02-XFER-P3-01`** (`R4_C02 P3-02`) — `actions/abode_beasts.rs:37-49`: `VALID_FORMATIONS` contains nonexistent `"dan_coc"` and omits `"dan_van_tran"`, `"ngu_hanh_dinh"`.
- **`RC02-XFER-P3-02`** (`R4_C02 P3-04`) — `actions/turn_cult_trib.rs:326-465`: empty `pending_tribulation_reward.choices` soft-lock & missing `"way"` reward handler.
- **`RC02-XFER-P3-03`** (`R4_C02 P3-05`) — `actions/{economy_craft.rs:15-17, turn_cult.rs:148-155, turn_cult_items.rs:253}`: zero-qty guards, unlimited `slotted_talismans`, zero-effect standalone `dan_doc`/`tam_ma`/`heal_pct` pill waste.
- **`RC02-XFER-P3-04`** (`R4_C02 P3-06`) — `actions/{refining_talisman.rs:20-47, 153, refining.rs:320, 364, 567, 636}`: `grant_refining_xp` hardcoded curve & missing `fail_xp_fraction: 0.5`; `>` vs `>=` roll asymmetry; silent tier clamping.
- **`RC02-XFER-P3-05`** (`R4_C02 P3-07`) — `actions/{abode_beasts.rs:265, beasts_colonies.rs:146-160, 451}`: dead predicate `|| (tx == 0 && ty == 0)` & stale colony `deploy_count`/mode sync.

---

## Rejected False Positives

All 5 items below were audited directly against v1 C++ `my-game-oracle/native/fight_core/src/build_compiler.hpp` and live `assets/data/combat_library.json` and confirmed **v1-exact** (applying the proposed "fixes" would break v1 combat parity):

1. **`FP-01` (`R4_C02 P2-03`) — `build_finalize.rs:194-206` `art_elements` count ignores `extra_elements_mask` and runs before `apply_art_tag_grants`**
   - **Disproof:** `build_compiler.hpp:5247-5260` computes `art_elements` strictly from `a.element` (bitmasked against `lib.base_element_mask`) and MUST run in step 6/7 **before** `tree_effects` (step 7) consumes `counts["art_elements"]` and produces `art_tag_grants` (step 8b at `build_compiler.hpp:5287-5352`). Independently confirmed PASS (v1 exact) by `R4_H05`.
2. **`FP-02` (`R4_C02 P2-02`) — `build_overrides.rs:36, 365-390` skips `"steps" | "empower" | "movements"` and drops `tags`/`dtype` propagation to `step.art`**
   - **Disproof:** `build_compiler.hpp:4000-4215` intentionally ignores `"steps"`, `"empower"`, `"movements"` in `apply_lib_art_overrides` and propagates the exact same 11 fields (`m_mult`, `cost`, `cd`, `element`, `extra_elements_mask`, `is_common_rolled`, `has_user_guard`, `group`, `group_hash`, `id`, `id_hash`) to `step.art`, preserving per-step `tags`/`dtype`. Independently confirmed PASS (v1 exact) by `R4_H05`.
3. **`FP-03` (`R4_C02 P2-04`) — `build_finalize.rs:445, 470-476, 512` global `any_dr_applied` skips multi-beast DR when mixed with a DR'd swarm**
   - **Disproof:** `build_compiler.hpp:6006, 6034, 6061` uses the exact same `bool any_dr_applied = false` gate, and live compilers (`fight_companions.rs:213`, `fight_compile_gear.rs:171`, `fighter_compiler.gd:2544`) apply DR upstream on both beasts and swarms before emitting JSON.
4. **`FP-04` (`R4_C02 P3-03`) — `build_finalize.rs:43-53` `adapted_copy` 0.90x scaling skips `step.art`**
   - **Disproof:** `build_compiler.hpp:4910-4916` scales only `art.{m_mult, heal, soul_pct}` and calls `rebuild_art_ctx(art, k)`. Furthermore, live `assets/data/combat_library.json` has **0** gated arts with `steps` (`58` arts with `steps`, `0` with `requires`).
5. **`FP-05` (`R4_H05 P3-2`) — `build_diagram.rs:38` uses `eff.min(50.0)` instead of `.clamp(0.0, 50.0)`**
   - **Disproof:** `build_compiler.hpp` computes `res_share * (1.0 - fmin(eff, 50.0) / 100.0)` so negative reserve efficiency penalizes reserve share; `sim-combat` is 100% v1-exact.

---

## Complete 132-Finding Traceability Matrix

| Source | Raw ID | Disposition | Target ID |
|---|---|---|---|
| `R4_N03` | `P0-1` | RC_02 Primary | `RC02-P0-01` |
| `R4_N03` | `P1-1` | RC_02 Primary | `RC02-P1-03` |
| `R4_N03` | `P1-2` | Duplicate Merged | `RC02-P1-04` |
| `R4_N03` | `P1-3` | RC_02 Primary | `RC02-P1-06` |
| `R4_N03` | `P2-1` | RC_02 Primary | `RC02-P2-08` |
| `R4_N03` | `P2-2` | Merged | `RC02-P2-08` |
| `R4_N03` | `P2-3` | Merged | `RC02-P2-08` |
| `R4_N03` | `P2-4` | RC_02 Primary | `RC02-P2-09` |
| `R4_N03` | `P2-5` | RC_02 Primary | `RC02-P2-10` |
| `R4_N03` | `P3-1` | Duplicate Merged | `RC02-P3-01` |
| `R4_N03` | `P3-2` | Merged | `RC02-P3-01` |
| `R4_N03` | `P3-3` | RC_02 Primary | `RC02-P3-02` |
| `R4_N03` | `P3-4` | RC_02 Primary | `RC02-P3-09` |
| `R4_H03` | `P0-01` | Duplicate Merged | `RC02-P0-01` |
| `R4_H03` | `P0-02` | Handoff (`sim-world`) | `RC02-XFER-P0-01` |
| `R4_H03` | `P1-01` | Handoff (RC_05) | `RC02-XFER-P1-02` |
| `R4_H03` | `P1-02` | Handoff (RC_05) | `RC02-XFER-P1-03` |
| `R4_H03` | `P1-03` | Handoff (RC_05) | `RC02-XFER-P1-04` |
| `R4_H03` | `P1-04` | Handoff (RC_05) | `RC02-XFER-P1-05` |
| `R4_H03` | `P1-05` | Handoff (RC_05) | `RC02-XFER-P1-06` |
| `R4_H03` | `P1-06` | Duplicate Merged (Handoff) | `RC02-XFER-P1-01` |
| `R4_H03` | `P2-01` | RC_02 Primary | `RC02-P2-11` |
| `R4_H03` | `P2-02` | Handoff (RC_05) | `RC02-XFER-P2-01` |
| `R4_H03` | `P2-03` | Handoff (RC_05) | `RC02-XFER-P2-02` |
| `R4_H03` | `P2-04` | Duplicate Merged | `RC02-P2-10` |
| `R4_H03` | `P2-05` | RC_02 Primary (P2→P3) | `RC02-P3-01` |
| `R4_H03` | `P2-06` | RC_02 Primary | `RC02-P2-15` |
| `R4_H03` | `P3-01` | RC_02 Primary | `RC02-P3-04` |
| `R4_H03` | `P3-02` | Merged | `RC02-P3-04` |
| `R4_H03` | `P3-03` | Merged | `RC02-P3-08` |
| `R4_H03` | `P3-04` | Merged | `RC02-P1-06` |
| `R4_H03` | `P3-05` | RC_02 Primary | `RC02-P3-03` |
| `R4_H03` | `P3-06` | Merged | `RC02-P2-09` (+ `P3-01`) |
| `R4_N04` | `P0-1` | RC_02 Primary | `RC02-P0-02` |
| `R4_N04` | `P0-2` | RC_02 Primary | `RC02-P0-04` |
| `R4_N04` | `P0-3` | Merged | `RC02-P0-04` |
| `R4_N04` | `P1-1` | RC_02 Primary | `RC02-P1-07` |
| `R4_N04` | `P1-2` | RC_02 Primary | `RC02-P1-04` |
| `R4_N04` | `P1-3` | RC_02 Primary | `RC02-P1-09` |
| `R4_N04` | `P1-4` | Merged | `RC02-P1-07` |
| `R4_N04` | `P1-5` | RC_02 Primary | `RC02-P1-08` |
| `R4_N04` | `P2-1` | RC_02 Primary | `RC02-P2-13` |
| `R4_N04` | `P2-2` | Duplicate Merged | `RC02-P1-10` |
| `R4_N04` | `P2-3` | RC_02 Primary | `RC02-P2-01` |
| `R4_N04` | `P2-4` | Merged | `RC02-P1-08` |
| `R4_N04` | `P2-5` | Merged | `RC02-P0-04` |
| `R4_N04` | `P3-1` | RC_02 Primary | `RC02-P3-05` |
| `R4_N04` | `P3-2` | RC_02 Primary | `RC02-P3-07` |
| `R4_N04` | `P3-3` | Duplicate Merged | `RC02-P2-14` |
| `R4_N04` | `P3-4` | Duplicate Merged | `RC02-P1-08` |
| `R4_N04` | `P3-5` | RC_02 Primary | `RC02-P3-06` |
| `R4_H04` | `P1-1` | Duplicate Merged | `RC02-P0-04` |
| `R4_H04` | `P1-2` | RC_02 Primary | `RC02-P1-10` |
| `R4_H04` | `P1-3` | Duplicate Merged | `RC02-P1-09` |
| `R4_H04` | `P1-4` | Duplicate Merged | `RC02-P1-08` |
| `R4_H04` | `P1-5` | RC_02 Primary | `RC02-P1-05` |
| `R4_H04` | `P1-6` | Duplicate Merged | `RC02-P1-07` |
| `R4_H04` | `P2-1` | Merged | `RC02-P2-01` |
| `R4_H04` | `P2-2` | Duplicate Merged | `RC02-P2-01` |
| `R4_H04` | `P2-3` | Merged | `RC02-P2-01` |
| `R4_H04` | `P2-4` | RC_02 Primary | `RC02-P2-14` |
| `R4_H04` | `P2-5` | Duplicate Merged | `RC02-P1-07` |
| `R4_H04` | `P2-6` | Duplicate Merged | `RC02-P1-07` |
| `R4_H04` | `P2-7` | Merged | `RC02-P1-08` |
| `R4_H04` | `P2-8` | RC_02 Primary | `RC02-P2-12` |
| `R4_H04` | `P2-9` | Duplicate Merged | `RC02-P1-04` |
| `R4_H04` | `P2-10` | Merged | `RC02-P0-04` |
| `R4_H04` | `P3-1` | Merged | `RC02-P3-05` |
| `R4_H04` | `P3-2` | Merged | `RC02-P3-06` |
| `R4_H04` | `P3-3` | Merged | `RC02-P2-12` |
| `R4_H04` | `P3-4` | Merged | `RC02-P1-10` |
| `R4_H04` | `P3-5` | Merged | `RC02-P3-07` |
| `R4_H04` | `P3-6` | Merged | `RC02-P0-04` |
| `R4_H04` | `P3-7` | Merged | `RC02-P3-07` |
| `R4_N05` | `P1-1` | RC_02 Primary (P1→P0) | `RC02-P0-03` |
| `R4_N05` | `P1-2` | RC_02 Primary | `RC02-P1-01` |
| `R4_N05` | `P2-1` | RC_02 Primary | `RC02-P2-03` |
| `R4_N05` | `P2-2` | RC_02 Primary | `RC02-P2-04` |
| `R4_N05` | `P2-3` | Merged | `RC02-P1-02` |
| `R4_N05` | `P2-4` | Merged | `RC02-P1-02` |
| `R4_N05` | `P2-5` | Merged | `RC02-P2-02` |
| `R4_N05` | `P2-6` | RC_02 Primary | `RC02-P2-05` |
| `R4_N05` | `P3-1` | RC_02 Primary | `RC02-P3-08` |
| `R4_N05` | `P3-2` | Merged | `RC02-P3-09` |
| `R4_N05` | `P3-3` | Duplicate Merged | `RC02-P2-02` |
| `R4_N05` | `P3-4` | Merged | `RC02-P1-01` |
| `R4_H05` | `P1-1` | Duplicate Merged | `RC02-P1-01` |
| `R4_H05` | `P2-1` | RC_02 Primary | `RC02-P2-02` |
| `R4_H05` | `P2-2` | RC_02 Primary | `RC02-P2-06` |
| `R4_H05` | `P2-3` | Merged | `RC02-P2-05` |
| `R4_H05` | `P2-4` | Duplicate Merged | `RC02-P1-02` |
| `R4_H05` | `P3-1` | Merged | `RC02-P2-06` |
| `R4_H05` | `P3-2` | False Positive | `FP-05` |
| `R4_H05` | `P3-3` | Merged | `RC02-P3-08` |
| `R4_H05` | `P3-4` | Merged | `RC02-P3-09` |
| `R4_H05` | `P3-5` | Merged | `RC02-P3-09` |
| `R4_H05` | `P3-6` | Merged | `RC02-P1-01` |
| `R4_C02` | `P0-01` | Duplicate Merged (P0→P1) | `RC02-P1-01` |
| `R4_C02` | `P0-02` | RC_02 Primary (P0→P1) | `RC02-P1-02` |
| `R4_C02` | `P0-03` | Handoff (RC_05) | `RC02-XFER-P0-02` |
| `R4_C02` | `P0-04` | RC_02 Primary | `RC02-P0-05` |
| `R4_C02` | `P1-01` | Handoff (RC_05) | `RC02-XFER-P1-07` |
| `R4_C02` | `P1-02` | Handoff (RC_05) | `RC02-XFER-P1-08` |
| `R4_C02` | `P1-03` | Handoff (RC_05) | `RC02-XFER-P1-09` |
| `R4_C02` | `P1-04` | Handoff (RC_05) | `RC02-XFER-P1-10` |
| `R4_C02` | `P1-05` | Handoff (RC_05) | `RC02-XFER-P1-11` |
| `R4_C02` | `P1-06` | Handoff (RC_05) | `RC02-XFER-P1-12` |
| `R4_C02` | `P1-07` | Handoff (RC_05) | `RC02-XFER-P1-13` |
| `R4_C02` | `P1-08` | Handoff (RC_05) | `RC02-XFER-P1-01` |
| `R4_C02` | `P1-09` | Handoff (RC_05) | `RC02-XFER-P1-14` |
| `R4_C02` | `P1-10` | RC_02 Primary (P1→P2) | `RC02-P2-07` |
| `R4_C02` | `P1-11` | Handoff (RC_05) | `RC02-XFER-P1-15` |
| `R4_C02` | `P1-12` | Handoff (RC_05) | `RC02-XFER-P1-16` |
| `R4_C02` | `P1-13` | Handoff (RC_05) | `RC02-XFER-P1-17` |
| `R4_C02` | `P1-14` | Handoff (RC_05) | `RC02-XFER-P1-18` |
| `R4_C02` | `P1-15` | Handoff (RC_05) | `RC02-XFER-P1-19` |
| `R4_C02` | `P2-01` | Handoff (RC_05) | `RC02-XFER-P2-03` |
| `R4_C02` | `P2-02` | False Positive | `FP-02` |
| `R4_C02` | `P2-03` | False Positive | `FP-01` |
| `R4_C02` | `P2-04` | False Positive | `FP-03` |
| `R4_C02` | `P2-05` | Handoff (RC_05) | `RC02-XFER-P2-04` |
| `R4_C02` | `P2-06` | Handoff (RC_05) | `RC02-XFER-P2-05` |
| `R4_C02` | `P2-07` | Handoff (RC_05) | `RC02-XFER-P2-06` |
| `R4_C02` | `P2-08` | Duplicate Merged (Handoff) | `RC02-XFER-P1-06` |
| `R4_C02` | `P2-09` | Handoff (RC_05) | `RC02-XFER-P2-07` |
| `R4_C02` | `P3-01` | Merged | `RC02-P0-02` |
| `R4_C02` | `P3-02` | Handoff (RC_05) | `RC02-XFER-P3-01` |
| `R4_C02` | `P3-03` | False Positive | `FP-04` |
| `R4_C02` | `P3-04` | Handoff (RC_05) | `RC02-XFER-P3-02` |
| `R4_C02` | `P3-05` | Handoff (RC_05) | `RC02-XFER-P3-03` |
| `R4_C02` | `P3-06` | Handoff (RC_05) | `RC02-XFER-P3-04` |
| `R4_C02` | `P3-07` | Handoff (RC_05) | `RC02-XFER-P3-05` |
