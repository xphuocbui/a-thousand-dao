RAW_INPUT: P0=8 P1=37 P2=40 P3=29
ROOT_CAUSES: P0=1 P1=8 P2=16 P3=21 FALSE_POSITIVES=1 DUPLICATES_MERGED=33
CROSS_CRATE_HANDOFFS: P0=5 P1=20 P2=6 P3=3

# Round 6 Root-Cause Interrogation & Consolidation — Lane `RC6_02` (Rules & Combat)

- **Date:** 2026-12-25 (Post-Wave 12)
- **Scope Owned (Wave 13 Disjoint Sub-Lanes):**
  - **Sub-Lane `2A`:** `v2/crates/sim-rules/**`
  - **Sub-Lane `2B`:** `v2/crates/sim-combat/**`
  - **Zero shared files** between `2A` and `2B`. Caller-only defects in `sim-session`, `sim-world`, `sim-story`, `assets/data`, and `v2/tests/sim-oracle-tests` are cleanly routed under **Cross-Crate Handoffs** and **Cross-Worker Swarm Interface Contract Table**.
- **Inputs Interrogated (`114` raw findings across `8` reports):**
  - Primary (`88`): `R6_N03.md` (`1/6/7/2 = 16`), `R6_H03.md` (`0/8/7/5 = 20`), `R6_N04.md` (`0/5/5/2 = 12`), `R6_H04.md` (`0/3/8/9 = 20`), `R6_N05.md` (`0/1/4/5 = 10`), `R6_H05.md` (`0/1/4/5 = 10`).
  - Cross-cutting rules/combat slices (`26`): `R6_X02.md` (`6/10/5/0 = 21`, full report) + `R6_X03.md` rules/combat slice (`1/3/0/1 = 5`: `X03-05`, `X03-09`, `X03-12`, `X03-13`, `X03-24`). *(The remaining `19` non-rules/combat items in `R6_X03.md` — `X03-01..04`, `X03-06..08`, `X03-10..11`, `X03-14..23` — belong to `RC6_03`/`RC6_04`/`RC6_05` and are excluded from `RC6_02`.)*
- **Verification Basis:** Direct read-only line-level interrogation against live `v2/crates/{sim-rules,sim-combat,sim-world,sim-story,sim-session}/**`, `v2/tests/sim-oracle-tests/fixtures/{combat_vectors.json,combat_dll_fuzz_200.jsonl}`, live `assets/data/*.json`, and v1 oracle `C:/Users/xphuo/IdeaProjects/my-game-oracle/{native/fight_core/src/,src/gameplay/}`. Zero `cargo`/`npm`/`pnpm`/`git` commands executed.
- **Exact Accounting Identity:**
  `RAW_INPUT (114) = IN_LANE_ROOT_CAUSES (46: 28 in 2A + 18 in 2B) + CROSS_CRATE_HANDOFFS (34: 29 sim-session + 4 sim-world + 1 sim-session/sim-world) + FALSE_POSITIVES (1) + DUPLICATES_MERGED (33)` -> **`46 + 34 + 1 + 33 = 114` (`0` dropped, `0` double-counted)**.

---

## Exact `[REGRESSION]` vs `[PRE-EXISTING]` Split (Post-Wave 8 `7e97463e8` Baseline)

| Bucket | P0 (`[REG]` / `[PRE]`) | P1 (`[REG]` / `[PRE]`) | P2 (`[REG]` / `[PRE]`) | P3 (`[REG]` / `[PRE]`) | Total (`[REG]` / `[PRE]`) |
|---|---:|---:|---:|---:|---:|
| **In-Lane `2A` (`sim-rules`)** | `0` (`0` / `0`) | `6` (`3` / `3`) | `11` (`7` / `4`) | `11` (`2` / `9`) | **`28`** (`12` / `16`) |
| **In-Lane `2B` (`sim-combat`)** | `1` (`0` / `1`) | `2` (`0` / `2`) | `5` (`0` / `5`) | `10` (`0` / `10`) | **`18`** (`0` / `18`) |
| **In-Lane Total (`ROOT_CAUSES`)** | **`1`** (`0` / `1`) | **`8`** (`3` / `5`) | **`16`** (`7` / `9`) | **`21`** (`2` / `19`) | **`46`** (`12` / `34`) |
| **Cross-Crate Handoffs (`sim-session`/`sim-world`)** | **`5`** (`5` / `0`) | **`20`** (`11` / `9`) | **`6`** (`4` / `2`) | **`3`** (`0` / `3`) | **`34`** (`20` / `14`) |
| **Combined Verified Total** | **`6`** (`5` / `1`) | **`28`** (`14` / `14`) | **`22`** (`11` / `11`) | **`24`** (`2` / `22`) | **`80`** (`32` / `48`) |

> **Provenance Note:** `R6_H05` lacked `git` and mis-tagged 5 pre-existing `sim-combat` findings (`F-01`, `F-02`, `F-03`, `F-06`, `F-10`) as `[REGRESSION]`. Cross-checking `R6_N05`'s Wave 8 (`7e97463e8`) diff baseline and `production/qa/swarm-audit-r5/R5_H05.md` proves all 18 in-lane `2B` (`sim-combat`) root causes are `[PRE-EXISTING]` (`0` Wave 9–12 regressions in `sim-combat`). In `2A` (`sim-rules`), `12` of `28` root causes are `[REGRESSION]`s introduced or partially landed in Waves 9–12 (notably `attempt.rs:409-413` from `RC502-P2-07`, `plan_refine` bounds from `RC502-P2-13`, `bilingual.rs` `en_PSEUDO` order, `prose_overlay.rs` expansion, `ManualAffinity::tech_kinds` from `RC502-P2-05`, and `cong_phap` `technique_entry_with_gd` partial rollout from `RC502-P2-06`).

---

## Wave 13 Disjoint Sub-Lane Partition (`0` Shared Files)

| Sub-Lane | Owned Paths (Strict) | P0 | P1 | P2 | P3 | Total | Critical Oracle / Merge Coordination |
|---|---|---:|---:|---:|---:|---:|---|
| **`2A`** | `v2/crates/sim-rules/**` | `0` | `6` | `11` | `11` | **`28`** | `DialogueExtras::speaker_sect_name` requires 1-line literal sync in `sim-story/src/interaction/dialogue_voice.rs:189-204`; split `prose_core_select.rs` & new `tests/rules_wave13_tests.rs` to stay `<= 780` LOC. |
| **`2B`** | `v2/crates/sim-combat/**` | `1` | `2` | `5` | `10` | **`18`** | **`RC602-P0-01` & `RC602-P2-16` impact `121` entries in `combat_vectors.json` (`trigger_action_pairs_379_of_379`)** because v1 C++ `build_compiler.hpp` shares the same schema omissions — MUST coordinate via `oracle_deviations.json` / fixture regeneration (see Interface Contract Table). Keep `sim_build.rs <= 780` LOC via extracted validator; new tests in `tests/combat_wave13_tests.rs`. |

---

## Cross-Worker Swarm Interface Contract Table

Every cross-crate signature, schema, or oracle-fixture boundary touched by Wave 13 `2A`/`2B` or required by `sim-world` / `sim-session` / `sim-story` / `sim-oracle-tests` workers:

| Contract ID | Producer Lane | Consumer Lane(s) | Exact Symbol / File | Current Signature / Behavior | Required Wave 13 Contract (Exact) | Breaking? |
|---|---|---|---|---|---|---|
| **`IC-01`** | `2A` (`sim-rules`) | `sim-story` (`RC6_04`) | `sim_rules::text::bilingual::DialogueExtras<'a>` (`bilingual.rs:50-85, 428`) | `DialogueRenderReq::speaker_sect` is used for both `sect_key` matching and `{sect}` substitution; `sim-story/src/interaction/dialogue_voice.rs:189-204` constructs `DialogueExtras { ... }` **without** `..DialogueExtras::default()`. | Keep `DialogueRenderReq` **unchanged** (`speaker_sect` stays internal `sect_key`). Add `pub speaker_sect_name: &'a str` (default `""`) to `DialogueExtras<'a>`. In `build_tokens` (`bilingual.rs:428`), emit `if !extras.speaker_sect_name.trim().is_empty() { extras.speaker_sect_name } else { req.speaker_sect }`. **Coordinated `sim-story` edit:** populate `speaker_sect_name` from `sect.name.as_str()` in `dialogue_voice.rs:189-204` & `429-436` (and add `..DialogueExtras::default()` at `:204`). | **YES (`E0063` at `dialogue_voice.rs:189`)** — merge `2A` + `sim-story` together or keep `dialogue_voice.rs` synced in Wave 13! |
| **`IC-02`** | `2A` (`sim-rules`) | `sim-session` (`RC6_05`) | `sim_rules::crafting::refinery::{RefineRequest, plan_refine}` (`refinery.rs:36-90, 314-432`) | All 4 external `sim-session` callers (`refining.rs`, `refining_quotes.rs`, `refining_talisman.rs`, `craft_abode_workshop.rs`) already use `..RefineRequest::default()`. `plan_refine` omits `OP_TEMPER_B` tier/skill cap & outputs source `grade`; omits `OP_REATTUNE_ART` `grade < 3`; omits `OP_TIER_RAISE` `tier == from_tier + 1`. | Add `pub realm_index: Option<usize>` (default `None` in `Default`, skipping realm gate when `None`) to `RefineRequest`. Enforce: `OP_TIER_RAISE`/`OP_COMMISSION` requires `req.tier == req.from_tier + 1` (`"invalid_tier"`); `OP_TEMPER_B` checks `tier_ceil = max_grade.min(req.tier + 2)` + `grade_cap(...)` (`"grade_cap_reached"`) and emits `out.grade = (req.grade + 1) as u32`; `OP_REATTUNE_ART` requires `req.grade >= 3` (`"grade_too_low"`); when `req.realm_index.is_some_and(|r| req.tier > r)` refuse `"realm_too_low"`; when `!gd.items_artifacts.bases.is_empty() && !req.base_id.is_empty()` validate `base_id` (`"unknown_base"`). | **NO** (all external callers use `..RefineRequest::default()`). |
| **`IC-03`** | `2A` (`sim-rules`) | `sim-session` (`RC6_05`) | `sim_rules::crafting::talismans::{TalismanDrawInput, plan_draw}` (`talismans.rs:215-298, 365-430`) | `0` external callers outside `sim-rules/tests/rules_crafting_tests.rs`; derives `Default`. `plan_draw` skips `realm_too_low`, `pattern_required` (`suc_dia`), Phù Bảo art validation/element, and rejects `tier == -1` on `is_phu_bao`. | Add `pub realm_index: Option<i64>` (default `None`), `pub known_pattern: Option<bool>` (default `None`), and `pub sealed_element: &'a str` (default `""`) to `TalismanDrawInput<'a>`. Allow `tier == -1` on `is_phu_bao` (resolving to `min_realm`). When `realm_index == Some(r)` enforce `!is_fixed && tier > r` (`"realm_too_low"`). When `requires_pattern == true && known_pattern == Some(false)` (or default `false` on explicit pattern check) refuse `"pattern_required"`. For `is_phu_bao`, validate `template_id` against `gd.combat_arts` (when populated) and map engine element slug (`fire->hoa`, `ice|water->thuy`, `wood->moc`, `metal->kim`, `earth->tho`, `lightning|thunder->loi`, `wind->phong`) unless `sealed_element` is non-empty. | **NO** (`0` callers outside `sim-rules`). |
| **`IC-04`** | `2A` (`sim-rules`) | `sim-session` (`RC6_05`) | `sim_rules::crafting::refinery_affixes::roll_weighted_affixes_gd` (`refinery_affixes.rs`) | Only unweighted `roll_affixes_for_element_gd` exists; F4 weighted affix biasing is missing. | Additive export `pub fn roll_weighted_affixes_gd(gd: &GameData, tier: usize, roles: &[String], element: &str, count: usize, affix_weights: &OrdMap<String, f64>, rng: &mut GodotPcg32) -> Vec<RolledAffix>` matching `item_factory.gd:655-685` (pre-filter `exclude_roles`, `element_bound && element.is_empty()`, `weight <= 0.0`; sort ascending by `id`; draw without replacement). | **NO** (purely additive). |
| **`IC-05`** | `2A` (`sim-rules`) | `sim-session` (`RC6_05`), `sim-world` (`RC6_03`) | `sim_rules::cultivation::{cong_phap, cong_phap_progress}` (`cong_phap.rs`, `cong_phap_progress.rs`) | `set_slot(person, gd, slot, key)` ignores `gd` for `technique_entry`; `main_entry`, `speed_factor`, `tech_power`, `season_tick`, `add_mastery` have no `gd` template fallback. | Switch `set_slot` internally to `technique_entry_with_gd(person, key, gd)` (unchanged signature). Add `_with_gd` companions (`main_entry_with_gd`, `speed_factor_with_gd`, `tech_power_with_gd`, `season_tick_with_gd`, `add_mastery_with_gd`) while keeping existing signatures intact. | **NO** (unchanged existing signatures + additive `_with_gd`). |
| **`IC-06`** | `2A` (`sim-rules`) | `sim-session` (`RC6_05`) | `sim_rules::dao::way_glimpse::ManualAffinity::from_person` (`way_glimpse.rs:42-76`) | Collects `tech_kinds` only from `slotted` (missing unslotted known techniques and `second_main_capability`), skips `templates` fallback when `t.def.is_none()`. `actions/dao.rs:620` passes `&manuals.tags` instead of `&manuals.tech_kinds`. | Keep `ManualAffinity` struct & `from_person(person, gd)` signature unchanged. Populate `out.tech_kinds` from all `person.techniques.keys()` via `technique_entry_with_gd`; use `slotted_with_cfg(person, &lc, &CongPhapConfig::from_game_data(gd))` and fall back to `gd.items_cong_phap.templates` for `elements`/`tags`. **Companion `sim-session` fix (`XHANDOFF-P2-01`):** pass `&manuals.tech_kinds` at `actions/dao.rs:620` & `turn_cult_treasures.rs:622`. | **NO**. |
| **`IC-07`** | `2B` (`sim-combat`) | `sim-oracle-tests`, `assets/data` | `sim_combat::compiler::{raw_expr, pack_expr, raw_art}` + `types::profile` (`RC602-P0-01`, `RC602-P2-16`) | Both v1 C++ `build_compiler.hpp:850-1560` and v2 Rust `raw_expr.rs` drop `target`/`to`, `c_trig`/`coef`, `share_max`/`pct_max`/`pct`/`hp_share`, `heal_share`/`hp_pct`, `count`, `for`, counter `dur`/`decay`, `"for": "art"`, and `!fl.has_kind` on buff `batch_ended`. **`121` of `379` entries in `combat_vectors.json` (`trigger_action_pairs_379_of_379`) assert v1 C++ bit-exact outputs on these exact effects!** | **CRITICAL GATE:** Fixing `raw_expr.rs` / `pack_expr.rs` / `raw_art.rs` / `profile.rs` in `2B` changes fight outputs on those `121` pairs (`Arcane Gate Blink`, `Backlash of Excess`, `Petals Fall Softly`, `Concussive Shockwave`, `After-Ring`, etc.). Coordinate Wave 13 `2B` with oracle-fixture owner: **(Recommended)** implement canonical key aliases + counter `dur`/`decay` + `!fl.has_kind` buff `batch_ended` in `2B`, register an explicit intentional deviation entry in `v2/tests/sim-oracle-tests/oracle_deviations.json`, and update/gate the affected `trigger_action_pairs` assertions (or regenerate `combat_vectors.json` after normalizing `assets/data/combat_effects.json`). **Do NOT land `RC602-P0-01`/`RC602-P2-16` blindly without the oracle-fixture update or CI `trigger_action_pairs_379_of_379` will fail.** | **ORACLE FIXTURE BREAK (`combat_vectors_oracle.rs`)** — no Rust API break. |
| **`IC-08`** | `2B` (`sim-combat`) | `sim-combat/tests/combat_dll_fuzz_oracle.rs` | `pack_action.rs:64`, `pack_profile.rs:273`, `raw_art.rs:184`, `constants.rs:677,690` (`RC602-P1-07`) | `v.as_f64().unwrap_or(0.0)` coerces `Value::Bool(true)` to `0.0` across 78 live boolean mod entries (19 keys). | Add `pub(super) fn val_as_f64_or_bool(v: &Value) -> f64` in `pack_expr.rs` and replace all 5 sites (+ deduplicate `raw_expr.rs:114-121`). Verified `0` bool-mod hits in `combat_dll_fuzz_200.jsonl` — **0% risk to existing oracle tests**. | **NO**. |
| **`IC-09`** | `2B` (`sim-combat`) | `sim-combat` runtime | `defence_shields::apply_wshields` (`defence_shields.rs:157,164,205-221`) (`RC602-P1-08`) | Defers `EventId::ShieldBroken` past `quiet_since`/`rest`/`ward_took` mutations and indexes `wshields[wi]` unchecked. | Fire `EventId::ShieldBroken` immediately after `w.left = 0.0` inside `if !no_wear` (matching `defence_path.hpp:374-388`) and guard `wi < f.side(dfn_idx).wshields.len()` before indexing at loop entry and before setting `quiet_since`. | **NO**. |
| **`IC-10`** | `2B` (`sim-combat`) | `sim-world`, `sim-session` | `Side::profile`, `Fight::init`, `LadderData`, `PanelJobIn` (`RC602-P2-12`, `RC602-P2-14`, `RC602-P3-15`) | `soak_runner_ratings.rs:209,343` constructs `PanelJobIn { profile: Profile, ... }`; `season_batch.rs` calls `run_panels_batch` & `LadderData::rung_profile(&self, realm, k) -> &Profile`. | Store `Arc<Profile>` internally on `Side::profile` and `LadderData::rungs: Vec<Vec<Arc<Profile>>>` (wrapping `NatalPatchState` as `Option<Box<NatalPatchState>>` default `None`). Keep `Fight::init(&Profile, &Profile, ...)`, `PanelJobIn::profile: Profile`, and `LadderData::rung_profile(&self, realm, k) -> &Profile` **100% source-compatible**; add `Fight::init_arc(Arc<Profile>, Arc<Profile>, ...)` and reuse worker `Box<Fight>` across probes in `ranking.rs:424-440`. | **NO** (if `PanelJobIn::profile` and `rung_profile -> &Profile` signatures are preserved). |
| **`IC-11`** | `2B` (`sim-combat`) | `sim-session` (`RC6_05`) | `tribulation_settle::settle_talismans` (`tribulation_settle.rs:126-132`) (`RC602-P3-18`) | Returns `input.phu_bao_charges_initial` instead of `-1` when `pb_used == 0`. | Return `-1` when `pb_used == 0` matching `tribulation_runner.gd:489, 500-512`. Verified safe: `turn_cult_trib.rs:451` already guards on `settle_plan.phu_bao_charges_used > 0`, and `combat_mechanics_ranking_oracle.rs:463` tests `pb_used == 2`. | **NO**. |
| **`IC-12`** | `sim-world` / `sim-session` | Consume existing `2A` APIs | `AllocProfile`, `SheetContext::dormant_formations`, `attempt::{q_desperate, q_retry, burn_cost}`, `dao::capability_param_f64`, `side_tree::refund_item_tree`, `tribulation_rules::sanctuary_bonus_rest_pulses` | All pure rules already exist in `sim-rules` / `sim-combat`, but callers bypass or mis-wire them (`XHANDOFF-P0-01`, `XHANDOFF-P1-03..07`, `XHANDOFF-P1-11`, `XHANDOFF-P1-18`). | Zero `sim-rules`/`sim-combat` API changes required; wire directly in `sim-world` (`RC6_03`) and `sim-session` (`RC6_05`) per Handoffs below. | **NO**. |

---

## Verified In-Lane Root Causes — P0 (`1` Total: `0` in `2A`, `1` in `2B`)

### `RC602-P0-01` `[Sub-Lane 2B: sim-combat]` `[PRE-EXISTING]` — Raw Effect Compiler Silently Zeroes 500+ Live `combat_effects.json` Actions, Inverts 23 Self-Buffs (`target: "own"`) onto the Enemy, Drops 16 Counter Fields (`dur`/`decay`/`start`), and Mis-Parses `"for": "art"`
- **Files:**
  - `v2/crates/sim-combat/src/compiler/raw_expr.rs:88-93, 128-165, 204-207, 265-274, 495-518`
  - `v2/crates/sim-combat/src/compiler/pack_expr.rs:85-96` (`apply_status_extra`)
  - `v2/crates/sim-combat/src/compiler/raw_art.rs:117-152` (`compile_raw_counter`)
  - `v2/crates/sim-combat/src/compiler/library_load.rs:339-359`
- **Raw Sources:** `R6_X02:P0-02` (primary), merged duplicates `R6_H05:F-05` (`P2`), `R6_X02:P2-05` (`P2` — its `RemoveArt`/`CopyFoeArt` default sub-claim links to `RC602-P3-17`).
- **Live Data & Oracle Interrogation Proof:**
  Direct scan of all `5,418` active (`not_run == false`) entries in `assets/data/combat_effects.json` (SHA-256 `4e41f80ccce3e1f1d552a792422419ccc598fd78b7639039f3c9495b4ff91595`, identical to v1 oracle):
  1. **Inverted Status Target (`raw_expr.rs:206`):** Reads only `"side"` (default `"foe"`), ignoring `"target"` (`315` uses) and `"to"` (`34` uses). **23 active Dao Way stealth/blink effects** (`Arcane Gate Blink`, `Cicada Shadow Slip`, `Cloak of Starless Night`, `Cloud Shroud`, `Curtain-Drop Feint`, `Formless and Unseen`, `Golden Cicada Sheds Its Shell`, etc.) author `{"status": {"target": "own", "id": "veiled", ...}}` and instead apply `veiled` **to the opponent**. Additionally, `apply_status_extra` (`pack_expr.rs:85-96`) reads only `"dur"`, ignoring `"for"` on **43** active status actions (e.g., `Concussive Shockwave`).
  2. **Zero-Damage Triggered Hits (`raw_expr.rs:152`):** `VerbId::FreeHit` reads only `"c"`, ignoring `"c_trig"` (`168` active actions, e.g., `Absolute Backlash Decree`, `Aftershock Slam`, `Concussive Shockwave`) and `"coef"` (`7` active actions) -> **175** triggered hits compile with `c = 0.0`.
  3. **Zero-Value Shields (`raw_expr.rs:265-274`):** `VerbId::Shield` reads only `"body"` and `"refill"`, ignoring `"share"` (`99`), `"share_max"` (`16`), `"pct"` (`14`), `"pct_max"` (`13`, e.g., `Answered Prayer`), `"hp_share"` (`12`), `"pct_max_hp"` (`9`) -> **163** active shield actions compile as complete no-ops.
  4. **Zero-Value Heals & Qi Gains (`raw_expr.rs:128-148`):** `VerbId::Heal` and `VerbId::GainQi` read only `"share"`, ignoring `"share_max"`, `"pct_max"`, `"pct"`, `"hp_share"`, `"pct_max_hp"`, `"pct_max_qi"`, `"qi_share"` -> **63** heals (`Absolute Scales`) and **63** Qi gains (`After-Ring`) compile with `share = 0.0`.
  5. **Broken Death-Refusal, Reflect & Cleanse/Strip (`raw_expr.rs:212-235, 420-435, 495-518`):** `VerbId::RefuseDown` ignores `"heal_share"` (`15`, `Celestial Pivot Protection`), `"hp_pct"` (`5`, `Boundless Heavenly Lifespan`), `"heal_pct"` (`2`); `VerbId::ReturnDamage` ignores `"pct"` (`13`, `Backlash of Excess`), `"pct_blocked"`/`"pct_absorbed"`/`"pct_max"`/`"pct_taken"` (`5`) -> **18** reflect actions deal `0` damage (`combat_vectors.json` literally records `Backlash of Excess` firing `40` rows with `d_a_dealt: 0.0`!); `VerbId::Cleanse` (`49` `"count"` uses) and `VerbId::Strip` (`21` `"count"` uses) ignore `"count"`.
  6. **Permanent Timed Counters & `"for": "art"` Leak (`raw_art.rs:117-152`, `raw_expr.rs:88-93`):** **13** active counters author `"dur"` (`Answered Prayer` `nguyen_vong_ans: 6.0`, `Apricot Grove Pulse`, `Crown of Sacred Madness`, `Dual-Elixir Synergy`, `Elusive Afterimage`, `Law of Mutual Restraint`, `Mirror Rebound`, `Nine-Turn Tripod Forge`, `Phantasmal Haze`, `Shedding the Husk`, `Shifting Aegis`, `Spirit-Ink Talisman`, `Vermilion-Ink Living Talisman`), **1** authors `"decay"` (`Selfless Evasion`: `4.0`), and **2** author `"start"` (`Bone Plates`, `Split the Blow` — benign because both also emit `fight_start` `counter.set`). `Eternal Nether Pyre` and `Tectonic Crucible` author `{"mod": {..., "for": "art"}}`, coerced to `mod_dur = 0.0` with no `CtxKind::Art` filter.
  - **CRITICAL ORACLE PARITY FINDING:** v1 C++ `native/fight_core/src/build_compiler.hpp:850-1560, 1703-1748` shares these exact schema omissions, and `combat_vectors_oracle.rs::trigger_action_pairs_379_of_379` asserts `TOL = 1e-9` parity against v1 C++ on **121 pairs** referencing these effects.
- **Concrete Fix Spec (Coordinated per `IC-07`):**
  1. In `raw_expr.rs` (`compile_raw_action`) and `pack_expr.rs` (`apply_status_extra`):
     - `Mod`: when `"for"` is a string (`"art"`), parse via `parse_ctx_kind` into `mod_filt_mut()` (and `temp_mod_filt_mut()`) instead of coercing to `0.0`.
     - `Status`: resolve side via `side -> target -> to` (`"own" | "self"` -> `side_foe = false`); in `apply_status_extra`, accept `"dur"` or `"for"`.
     - `FreeHit`: resolve `c` via `c -> c_trig -> coef`.
     - `Heal` / `GainQi` / `BurnQi` / `BurnLife`: resolve share via `share -> share_max -> hp_share/qi_share`, or `pct`/`pct_max`/`pct_max_hp`/`pct_max_qi` divided by `100.0`.
     - `Shield`: support `body`, `refill`, plus `share` / `share_max` / `hp_share` / `pct / 100.0` / `pct_max / 100.0` / `pct_max_hp / 100.0` mapped to body-shield bar (`body`) or timed ward shield when `dur`/`for` is set.
     - `RefuseDown`: resolve via `hp_share -> heal_share -> hp_pct / 100.0 -> heal_pct / 100.0`.
     - `ReturnDamage`: resolve via `share -> pct / 100.0 -> pct_blocked/pct_absorbed/pct_max/pct_taken / 100.0`.
     - `Cleanse` / `Strip`: resolve `n` via `n -> count -> stacks`.
  2. In `raw_art.rs::compile_raw_counter` and `library_load.rs:339-359`: forward `"dur"` as `each_for` (when `each_for == 0.0`) and `"decay"` as `decay_per_pulse` (when `decay_per_pulse == 0.0`).
  3. **Gate:** Land jointly with `v2/tests/sim-oracle-tests/oracle_deviations.json` deviation record + updated `combat_vectors_oracle.rs` allowlist/regenerated fixture (per `IC-07`).

---

## Verified In-Lane Root Causes — P1 (`8` Total: `6` in `2A`, `2` in `2B`)

### `RC602-P1-01` `[Sub-Lane 2A: sim-rules]` `[PRE-EXISTING]` — `items::sets::active_mod_sources` Drops `artifact_attack_pct` from `tb-xich-kim-furnace` Set Bonus
- **File:** `v2/crates/sim-rules/src/items/sets.rs:123-126` (consumed by `character/stat_sheet_phases.rs:561`)
- **Raw Source:** `R6_N04-01`
- **Oracle & Data Proof:** `assets/data/items_sets.json` (`tb-xich-kim-furnace`, 2-piece bonus) defines `{"key": "artifact_attack_pct", "value": 6, "scope": []}`. `assets/data/character_stat_labels.json` registers `"artifact_attack_pct"` with `fight_only = false`. Oracle `stat_sheet.gd:950-957, 1008-1011` filters `_ARTIFACT_LOCAL_SET` ONLY on individual item affixes (`_add_item_lines:679, 793`), NEVER on set bonuses. Yet `sets.rs:123-125` executes `if is_artifact_local(&m.stat) { return false; }`, silently dropping `+6% artifact_attack_pct`.
- **Concrete Fix Spec:** Remove `if is_artifact_local(&m.stat) { return false; }` (and unused `is_artifact_local` import) from `sets.rs:123-125`; keep only the `character_stat_labels` / `fight_only` filter and update rustdoc. (Delta: `-4` LOC -> `134` LOC.)

### `RC602-P1-02` `[Sub-Lane 2A: sim-rules]` `[PRE-EXISTING]` — `DialogueRenderReq::speaker_sect` Conflates Internal `sect_key` with Player-Facing `{sect}` Display Name
- **File:** `v2/crates/sim-rules/src/text/bilingual.rs:36-38, 50-85, 428, 553, 588, 647` (interface contract `IC-01` with `sim-story/src/interaction/dialogue_voice.rs:189-204, 229-232, 365, 429-436`)
- **Raw Source:** `R6_N04-02`
- **Oracle & Data Proof:** Oracle `dialogue_voice.gd:585, 675, 769` matches `sect_keys` against `sect.key` (snake_case, e.g., `"tuyet_van_tong"`) while `dialogue_voice.gd:1367, 1396` substitutes `{sect}` with `sect.name` (`"Tuyết Vân Tông"`). Live data uses `{sect}` in 14 VI / 13 EN / 13 `zh_CN` authored lines. `bilingual.rs:428` binds `("sect", req.speaker_sect)` directly, leaking raw snake_case keys into player-facing dialogue whenever `dialogue_voice.rs` passes `s.key.as_str()`.
- **Concrete Fix Spec:** Add `pub speaker_sect_name: &'a str` (default `""`) to `DialogueExtras<'a>` in `bilingual.rs` and substitute `if !extras.speaker_sect_name.trim().is_empty() { extras.speaker_sect_name } else { req.speaker_sect }` at `bilingual.rs:428`, keeping `req.speaker_sect` strictly for `sect_key` matching. Coordinate `sim-story` edit per `IC-01`. (Delta: `+6` LOC.)

### `RC602-P1-03` `[Sub-Lane 2A: sim-rules]` `[REGRESSION]` — `refinery::plan_refine` Omits `OP_TEMPER_B` Tier/Skill `grade_cap_reached` + Outputs Unchanged Grade, Omits `OP_REATTUNE_ART` `grade_too_low` & `OP_TIER_RAISE` `tier == from_tier + 1`, and `refinery_fuel.rs:59` Zeroes `grades_max` on Empty `GameData`
- **Files:** `v2/crates/sim-rules/src/crafting/refinery.rs:314-432`, `v2/crates/sim-rules/src/crafting/refinery_fuel.rs:59`
- **Raw Sources:** `R6_N04-03` (primary, `[REGRESSION]` from Wave 12 `RC502-P2-13`), merged duplicate `R6_H04-02`.
- **Oracle Proof:** `refinery.gd:1503, 1514, 2645-2675, 3002-3003`:
  1. `OP_TEMPER_B` enforces `tier_ceil = min(grades_max, tier + 2)` and `cap = grade_cap(tier, skill_lv, avg_rarity, rgc)` (`"grade_cap_reached"`), and advances `grade` to `cur_grade + 1` (`plan_refine:426` currently emits `req.grade as u32`, leaving output grade unchanged!).
  2. `OP_REATTUNE_ART` refuses `cur_grade < 3` with `"grade_too_low"`.
  3. `OP_TIER_RAISE` / `OP_COMMISSION` must require `req.tier == req.from_tier + 1` (`"invalid_tier"`), otherwise `compute_fuel_kiln` bills `from_tier` while difficulty/skill/`v_req`/`out.tier` read arbitrary `req.tier`.
  4. `refinery.gd:1503, 1514` checks `unknown_base` and `realm_too_low`.
  5. `refinery_fuel.rs:59` evaluates `gd.items_artifacts.grades.len().saturating_sub(1)` to `0` when `grades` is empty (contrasting `refinery.rs:321` default `4`).
- **Concrete Fix Spec (per `IC-02`):**
  1. Default `grades_max` to `4` when `gd.items_artifacts.grades.is_empty()` in `refinery_fuel.rs:59`.
  2. Add `pub realm_index: Option<usize>` (default `None`) to `RefineRequest`.
  3. In `plan_refine`: enforce `req.tier == req.from_tier + 1` for `OP_TIER_RAISE`/`OP_COMMISSION` (`"invalid_tier"`); enforce `tier_ceil` and `grade_cap` (`"grade_cap_reached"`) and emit `grade: (req.grade + 1) as u32` for `OP_TEMPER_B`; enforce `req.grade >= 3` (`"grade_too_low"`) for `OP_REATTUNE_ART`; enforce `realm_too_low` when `req.realm_index.is_some_and(|r| req.tier > r)` and `unknown_base` when `!gd.items_artifacts.bases.is_empty() && !req.base_id.is_empty()` and base is absent. (Delta: `+38` LOC -> `refinery.rs` `517` LOC.)

### `RC602-P1-04` `[Sub-Lane 2A: sim-rules]` `[PRE-EXISTING]` — `talismans::plan_draw` & `template_facts` Skip `realm_too_low`, `pattern_required` (`suc_dia`), Phù Bảo Art Validation/Element Derivation, and Reject `-1` Tier Sentinel
- **File:** `v2/crates/sim-rules/src/crafting/talismans.rs:215-298, 365-430`
- **Raw Sources:** `R6_H04-01` (primary), merged duplicates `R6_N04-09` (`P2`), `R6_H04-07` (`P2`).
- **Oracle & Data Proof:**
  1. Live `assets/data/crafting_talismans.json` marks `suc_dia` (`Súc Địa Phù`) with `"requires_pattern": true`. Oracle `talismans.gd:1372-1383` refuses `!is_fixed && tier > realm_index` (`"realm_too_low"`) and `requires_pattern && !has_talisman_pattern` (`"pattern_required"`). `TalismanDrawInput` lacks both fields.
  2. Oracle `talismans.gd:1915, 2094-2144`: Phù Bảo seals a known combat art (`gd.combat_arts`), validating existence/sealability and deriving `element` from the art's engine element (mapped to game element). `template_facts:263-296` accepts any non-empty string (`"fire_talisman"` in `rules_crafting_tests.rs:201`!) and looks up `element` in the slip-talisman table (yielding `""` for every real combat art).
  3. `plan_draw:371` refuses `input.tier == -1` on `is_phu_bao` with `"invalid_tier"` even though `resolve_tier:309-315` and `effective_difficulty:76-82` explicitly support `-1` as the `min_realm` sentinel.
- **Concrete Fix Spec (per `IC-03`):** Add `realm_index: Option<i64>`, `known_pattern: Option<bool>`, and `sealed_element: &'a str` to `TalismanDrawInput` (default `None`/`""`). Allow `input.tier == -1` on `is_phu_bao` before bounds checks; enforce `realm_too_low` and `pattern_required`; for `is_phu_bao`, resolve `template_id` in `gd.combat_arts` (when non-empty) and map engine element -> game element (`sealed_element` override supported). (Delta: `+35` LOC -> `talismans.rs` `604` LOC.)

### `RC602-P1-05` `[Sub-Lane 2A: sim-rules]` `[REGRESSION]` — `bilingual::render_dialogue_with_meta` Applies `en_PSEUDO` After Token Substitution, Mangling Dynamic Names
- **File:** `v2/crates/sim-rules/src/text/bilingual.rs:246-247, 378`
- **Raw Source:** `R6_N04-04` (`[REGRESSION]` introduced in Waves 9–12)
- **Oracle Proof:** Oracle `src/ui/l10n/loc.gd:246-248, 268-271` (and sibling `prose.rs:501-505`, `tier2.rs:117-118`) apply Formula F3 `pseudo_transform` **before** `substitute_tokens` so `{npc}`, `{player}`, `{place}`, `{spouse}`, `{sect}` remain verbatim. `bilingual.rs:246-247` runs `pseudo_transform(&text_en, ...)` after `render_from_table` already substituted tokens, corrupting dynamic names (`Han -> Hận`, `Lin -> Lỉn`).
- **Concrete Fix Spec:** Thread `is_pseudo: bool` into `render_from_table` / `fallback_line` / composed EN fallback so `pseudo_transform(tpl, DEFAULT_PSEUDO_EXPANSION_PCT)` runs on the raw template **before** `substitute_tokens` (skipping `tidy_line` capitalization mutation on `««...»»` delimiters), while leaving `RenderedDialogue.text_en` untransformed. (Delta: `+12` LOC.)

### `RC602-P1-06` `[Sub-Lane 2A: sim-rules]` `[REGRESSION]` — `prose_overlay::core_from_bank` Drops `"tick_duel_kill"` (`"[tick_duel_kill]"` Leak) and Key Normalizations / Sub-Bank Routing Across 9 Chronicle Event Families
- **File:** `v2/crates/sim-rules/src/text/prose_overlay.rs:407-485` -> **extract to new `v2/crates/sim-rules/src/text/prose_core_select.rs`** (`<= 780` LOC guard!)
- **Raw Sources:** `R6_N04-05` (primary, `[REGRESSION]`), merged duplicate `R6_H04-03` (`"tick_duel_kill"` missing arm -> emits raw `"[tick_duel_kill]"`).
- **Oracle & Data Proof:** Verified against `prose_composer.gd:2609-2890` and live `assets/data/l10n/{en,vi}/prose_composer.json`:
  - `"tick_duel_kill"` has no arm in `core_from_bank:441-470` (live JSON only has `cores_coloc_duel`), causing `render_event` to output literal `"[tick_duel_kill]"`.
  - 9 chronicle families omit v1 normalizations/sub-bank routing: `tie_end` (`tie_kind` aliases + `divorced`), `coloc_bond`/`bond_formed` (`ket_nghia->sworn`, `su_do->master_disciple`, `reconcile`, `renewed_bond`, fallback `"friend"`), `coloc_duel`/`duel_*` (`lethal == "true"`, `upset == "true"`, fallback `"victory"`), `milestone_outcome`/`milestone_complete` (outcome aliases + setback-by-kind + success-kind aliases), `sect_schism` (`*_splinter` when `other_sect` non-empty), `sect_succession` (`natural`/`violent`/`coup`/`vacant`), `great_power_shift` (`hegemon_changed->hegemon_change`, `entered_top6->top6_enter`, `exited_top6->top6_exit`), `ruin_formed`/`ruin_deepened` (`already_ruined`), and `arc_fallback` (`reason`, `actor_possessed->possessed`, `player_courting->courting`, `"closure"` fallback).
- **Concrete Fix Spec:** Extract `core_from_bank` (plus cause inference from `RC602-P2-04`) into a new sibling module `v2/crates/sim-rules/src/text/prose_core_select.rs` porting all 9 families + `"tick_duel_kill" => ("cores_coloc_duel", outcome_or("lethal"))` verbatim from `prose_composer.gd:2609-2890`. Keeps `prose_overlay.rs` at `~620` LOC (`<= 780`).

### `RC602-P1-07` `[Sub-Lane 2B: sim-combat]` `[PRE-EXISTING]` — Packed/State/Prep JSON Unpackers Coerce All JSON Boolean Modifiers (`true`) to `0.0`
- **Files:**
  - `v2/crates/sim-combat/src/compiler/pack_action.rs:64`
  - `v2/crates/sim-combat/src/compiler/pack_profile.rs:273`
  - `v2/crates/sim-combat/src/compiler/raw_art.rs:184`
  - `v2/crates/sim-combat/src/compiler/constants.rs:677, 690`
  - `v2/crates/sim-combat/src/compiler/pack_expr.rs` (shared helper)
- **Raw Sources:** `R6_N05:F-01` (primary), merged duplicate `R6_X02:P0-03` *(calibrated `P0 -> P1`: live v2 `compile_build_json` compiles effects through `raw_expr.rs:114-121` which ALREADY handles `Value::Bool`, live `states[].mods` and `prep_choices` currently have `0` boolean mods, and `combat_dll_fuzz_200.jsonl` has `0` boolean mods; still `P1` because any v1 `NativeFightPack` profile with any of the 78 live boolean modifiers across 19 keys — `ignore_block`, `unmoved`, `sure_crit`, `shield_no_wear`, `no_evade`, `status_immune`, `untargetable`, etc. — zeroes all of them)*.
- **Oracle Proof:** `native/fight_core/src/pack_common.hpp:1529, 2738, 2760, 3449` and `build_compiler.hpp:1803` read modifier values via `Adapter::as_double(v)` (`Variant(true) -> 1.0`). Rust calls `v.as_f64().unwrap_or(0.0)` -> `0.0` for `Value::Bool(true)`.
- **Concrete Fix Spec (per `IC-08`):** Add `pub(super) fn val_as_f64_or_bool(v: &Value) -> f64` in `pack_expr.rs` and replace `as_f64().unwrap_or(0.0)` at all 5 sites (+ deduplicate `raw_expr.rs:114-121`).

### `RC602-P1-08` `[Sub-Lane 2B: sim-combat]` `[PRE-EXISTING]` — `defence_shields::apply_wshields` Defers `EventId::ShieldBroken` Past Mutations and Indexes `wshields[wi]` Without Bounds Guard
- **File:** `v2/crates/sim-combat/src/defence_shields.rs:157, 164, 205-221`
- **Raw Source:** `R6_H05:F-01` *(tag corrected from `[REGRESSION]` to `[PRE-EXISTING]` via Wave 8 diff check)*
- **Oracle Proof:** Oracle `native/fight_core/src/defence_path.hpp:374-388` fires `EV_SHIELD_BROKEN` immediately after `w.left = 0.0` inside `if (!no_wear)`, BEFORE updating `w.quiet_since = f.t`, `rest -= soak`, `ward_took += soak`, and `tel->ward_sh += soak`. Rust defers `EventId::ShieldBroken` to lines 220–221 (after those mutations) and caches `n_ws` at line 157 with unchecked indexing at lines 164 and 214 (unlike `sweep_wards` at `engine/hit_dot_soul.rs:45-49`), risking an out-of-bounds panic if a `ShieldBroken` listener shrinks `wshields`.
- **Concrete Fix Spec (per `IC-09`):** Guard `if wi >= f.side(dfn_idx).wshields.len() { break; }` at loop entry; inside `if !no_wear` when `w.left <= 1e-9`, set `w.left = 0.0`, drop the mutable borrow, and fire `EventId::ShieldBroken` immediately before updating `quiet_since` (re-checking `wi < f.side(dfn_idx).wshields.len()`), `*rest`, `*ward_took`, and `t.ward_sh`. (Delta: `+6` LOC -> `defence_shields.rs` `277` LOC.)

---

## Verified In-Lane Root Causes — P2 (`16` Total: `11` in `2A`, `5` in `2B`)

### Sub-Lane `2A` (`sim-rules`, 11 P2)

- **`RC602-P2-01` `[PRE-EXISTING]` (`dao/mastery.rs:563-621, 668-682`):** `classify_cluster_nodes` uses `OrdMap` (alphabetical order) instead of node-ID insertion order, breaking exact weight ties wrong on **2 of 863 live clusters** in `assets/data/dao_do_map.json` (`9508` node `5235`: `breakthrough_chance=4.0` vs `attack_pct=4.0` -> v2 `water_ice`, v1 `cult_breakthrough`; `9734` node `6695`: `breakthrough_chance=4.0` vs `art_speed_pct=4.0` -> v2 `art_tempo`, v1 `cult_breakthrough`), plus `area_fallback_groups` JSON-vs-`dao_do_mastery.gd:565-576` drift (`border:hoa:tho`, `border:tho:kim`, `var:phong`). *(Raw: `R6_N03:P2-1`.)* **Fix:** Track first-seen rank `(f64, usize)` / insertion-ordered `Vec` for `w_stat`, `area_counts`, and `offense_groups` so ties match `dao_do_mastery.gd:447-492`, and reconcile `area_fallback_groups`.
- **`RC602-P2-02` `[REGRESSION]` (`dao/way_glimpse.rs:42-76`):** `ManualAffinity::from_person` collects `tech_kinds` only from `cong_phap::slotted` (missing unslotted known techniques in `person.techniques` per `dao_way.gd:1584-1595` and ignoring `CongPhapConfig::second_main_capability`), and skips `gd.items_cong_phap.templates` when `t.def` is `None`. *(Raw: `R6_H03:P2-02`; also noted in `R6_N03:P2-2` & `R6_X02:P2-01`.)* **Fix:** Iterate `person.techniques.keys()` via `technique_entry_with_gd` for `out.tech_kinds`; use `slotted_with_cfg` and fall back to `gd.items_cong_phap.templates` for `elements`/`tags`.
- **`RC602-P2-03` `[REGRESSION]` (`cultivation/cong_phap_progress.rs:134, 257`, `cultivation/cong_phap.rs:261-299, 347, 488, 631`):** `set_slot` (which already takes `gd`), `add_mastery`, `main_entry`, `speed_factor`, and `tech_power` skip `gd.items_cong_phap.templates` when `PersonTechRecord::def` is `None`, letting unhydrated techniques bypass slot-kind/root checks or default to Tier-0 1-layer. *(Raw: `R6_N03:P2-7`, merged `R6_H03:P2-06`.)* **Fix:** Switch `set_slot` to `technique_entry_with_gd(person, key, gd)` and add `_with_gd` variants per `IC-05`.
- **`RC602-P2-04` `[REGRESSION]` (`text/prose_overlay.rs:45-57, 219-248`):** `assemble` omits `_infer_cause_key` + `cause_phrases_with_{item,sect,place}` anchoring (`prose_composer.gd:2430-2605`) and unconditionally maps empty `{target}` to hostile `"unknown_target"` instead of `"unknown_companion"` on positive bond/protege/bereavement/non-hostile memory events (`prose_composer.gd:3171-3199`). *(Raw: `R6_N04-06`.)* **Fix:** Port cause inference/anchoring into `prose_core_select.rs` and select `"unknown_companion"` for positive/mourning events at `prose_overlay.rs:223`.
- **`RC602-P2-05` `[REGRESSION]` (`text/prose.rs:220, 280-295, 420-477`, `text/prose_tables.rs:313-331`, `text/prose_overlay.rs:94-127, 170-182, 488-513, 567-626`):** Incomplete `is_violent_beat` (`prose_composer.gd:3233-3246`), missing `is_non_lethal_non_death` on `somber_coda` (`1369-1384`), `body_has_leaving` hardcoded `false` on `coda_leads` + single-locale participle check, missing `sect_succession` `"vacant"`/`"sect_dissolution"` and `"mentor_betrayal"` checks, `inflection_pool` omissions (wedding, `sect_succession`, mourning `guarded_default`, `reclusive` duel exclusion), and opening/coda general-pool merging & FNV-1a slot-key drift (`"open"`/`"coda"`/`"coda_lead"`). *(Raw: `R6_N04-07`, merged `R6_H04-09`, `R6_H04-19`.)* **Fix:** Align filter context, pool merging, and `mood_of` with `prose_composer.gd`.
- **`RC602-P2-06` `[PRE-EXISTING]` (`text/chronicle_prose.rs:268-276, 343-351`):** `compose_colocation` and `compose_ruin_formed` interpolate raw Vietnamese dynamic place names into English strings without calling `super::prose::localize_dynamic_place_name(place_name, true)`. *(Raw: `R6_N04-08`.)* **Fix:** Run `localize_dynamic_place_name(..., true)` on `where_en` (and place-subject kinds in `compose_living_era`/`compose_evergreen`).
- **`RC602-P2-07` `[REGRESSION]` (`text/bilingual.rs:212-285`):** `RenderedDialogue.source_tier` is unconditionally bound from `dl_vi` instead of the active locale's winning branch (`en`, `en_PSEUDO`, `zh_CN`), plus FNV-1a dialogue salt schema drift vs `dialogue_voice.gd`. *(Raw: `R6_N04-10`, merged `R6_H04-10`.)* **Fix:** Return `(text, active_source_tier)` from the active locale branch (and document or align salt schema).
- **`RC602-P2-08` `[PRE-EXISTING]` (`crafting/alchemy.rs:358-374`):** `plan_craft` silently skips unknown `MainHerb` IDs missing from `herb_defs`, leaving `need_value = "0.0000"`. *(Raw: `R6_H04-05`.)* **Fix:** Refuse with `CraftPlan::refused("unknown_herb", ...)` when a `MainHerb` ID is absent from `herb_defs`.
- **`RC602-P2-09` `[PRE-EXISTING]` (`crafting/refinery_affixes.rs:85-169`):** Missing F4 weighted affix draw path (`item_factory.gd:655-685`), blocking `f4_element_affixes`/`f4_kind_affixes`/`affix_bias_k`. *(Raw: `R6_H04-06`.)* **Fix:** Add `roll_weighted_affixes_gd` per `IC-04`.
- **`RC602-P2-10` `[REGRESSION]` (`text/tier2.rs:353-361`):** `merge_dialogue_overlay_doc` triggers `merge_dialogue_structural_only` only when `address_mode == "relational"`, risking EN prose bleed if a direct caller passes a partial `zh_CN` map omitting `address_mode`. *(Raw: `R6_H04-08`.)* **Fix:** Also guard on `primary.get("locale").and_then(DataVal::as_str).is_some_and(|l| l.starts_with("zh"))` (or pass explicit locale).
- **`RC602-P2-11` `[REGRESSION]` (`tests/{dao_tests,rules_core_tests,rules_crafting_tests}.rs` -> new `tests/rules_wave13_tests.rs`):** Vacuous alchemy kiln-fallback test (`rules_crafting_tests.rs:138-193` uses `0`-fuel `bt_recipe` with `purse_lt = 1_000 > 50`, so `q.use_gp_kiln == false` is never exercised; **NOTE:** `R6_H04-04`'s claim against `alchemy.rs:323` is **REJECTED** — do NOT edit `alchemy.rs:323`), loose `en_PSEUDO` test (`:388-395`), `0` real-overlay prose/dialogue tests, and missing unit tests for `ManualAffinity`/`tech_kinds`, `allocate_npc_masteries_scored`, Cap #22/#23, `dormant_formations`, `refinery_fuel`, `items/{stats,slots}`, `beasts`. *(Raw: `R6_H03:P2-07`, merged `R6_H04-11`, `R6_N04-12`, `R6_H04-04` [test half only].)* **Fix:** Add comprehensive deterministic & real-asset tests in `v2/crates/sim-rules/tests/rules_wave13_tests.rs` (keeping existing test files `<= 780` LOC).

### Sub-Lane `2B` (`sim-combat`, 5 P2)

- **`RC602-P2-12` `[PRE-EXISTING]` (`types/state.rs:542-568`, `engine/init_log.rs:106-107`):** `Side::reset` executes `*self = Self { sts, ..Self::default() }`, which allocates and immediately drops a fresh `Vec<StatusState>`(64) (~10 KB+) AND discards ~30 reusable per-side `Vec`/`OrdMap` capacities every fight. *(Raw: `R6_N05:F-02`, merged `R6_H05:F-02`.)* **Fix:** Reset scalar/array fields in place and `.clear()` all reusable collections without calling `Self::default()`.
- **`RC602-P2-13` `[PRE-EXISTING]` (`engine/pulse.rs:473-485, 545-586`):** `pulse_expiries` and `pulse_cleanse_ward` move `s.buffs`/`s.debuffs` out via `std::mem::take` before calling `self.m(..., BatchDecayShare|BatchDecayFlat, ...)` / `self.held_fast(&x)` (`TalismanFast`), so conditional/scaled modifiers observe empty stack vectors (oracle `fight_engine.hpp:1744-1753, 1828-1865` iterates in place). *(Raw: `R6_N05:F-03`.)* **Fix:** Iterate by index `0..len` while keeping `s.buffs`/`s.debuffs` intact, accumulate `kept`, and commit after the loop.
- **`RC602-P2-14` `[PRE-EXISTING]` (`engine/mod.rs:184-185`, `effects/fire.rs:18,21`, `effects/mod_eval.rs:84-92,259`, `engine/act.rs:65,253,489-490`, `engine/defeat.rs:81-216`, `ranking.rs:424-440`, `ranking_walk.rs:12-30,85`):** Per-fight/per-event deep clones of `Profile`, `EffectDef`, `ArtDef`, `conds`, `listeners`, `culls`, full `Profile` duplication per ladder rung, and per-probe `Box<Fight>` allocation in single-job parallel ranking. *(Raw: `R6_N05:F-04`, merged `R6_H05:F-03`.)* **Fix (per `IC-10`):** Share `Arc<Profile>` on `Side::profile` (zero-clone refcount in `fire`/`mod_eval`/`defeat_check`), move cheap readiness/stock guards ahead of clones in `act.rs`, share immutable sub-trees or `Arc<Profile>` across `LadderData::rungs`, and reuse worker `Box<Fight>` across probes in `ranking.rs`.
- **`RC602-P2-15` `[PRE-EXISTING]` (`compiler/raw_art.rs:424, 437, 442`, `compiler/sim_build.rs:598, 611, 616`):** Missing compile-time R11 `soul_part <= 0.30 + 1e-9`, `charges >= 1`, and `talisman_tier` bounds validation (already enforced in `build_overrides.rs:146-167, 289-297` and `build_compiler.hpp:2269-2327`). *(Raw: `R6_N05:F-05`.)* **Fix:** Add shared `pub(super) fn validate_art_bounds(...) -> Result<(), String>` in `raw_art.rs` and call from both `compile_raw_art_json` and `sim_build.rs` (removing `.max(1)` silent clamp while keeping `sim_build.rs <= 776` LOC).
- **`RC602-P2-16` `[PRE-EXISTING]` (`types/profile.rs:415-423`, `engine/pulse.rs:536-543`, `engine/statuses.rs:311-317`):** `has_buff_batch_ended_listener` requires `fl.has_kind && fl.kind == CtxKind::Buff`, skipping **12** active `batch_ended` records in `combat_effects.json` that omit `filter.kind` — including buff-expiry effects `Eternal Return` and `Petals Fall Softly` which therefore never fire on buff expiry. *(Raw: `R6_H05:F-04`.)* **Fix (coordinated with `IC-07`):** Treat `!fl.has_kind || fl.kind == CtxKind::Buff` as a buff `batch_ended` listener (and coordinate with `combat_vectors.json` / explicit `"kind"` tagging in `assets/data/combat_effects.json`).

---

## Verified In-Lane Root Causes — P3 (`21` Total: `11` in `2A`, `10` in `2B`)

### Sub-Lane `2A` (`sim-rules`, 11 P3)
- **`RC602-P3-01` `[REGRESSION]` (`cultivation/attempt.rs:399-414`):** Wave 12 (`RC502-P2-07`) clamped `unmit_gained` to `tam_ma_max - tm_before` while `out.tam_ma_gained` (`add_tam_ma`) returns unclamped `applied` (`character_rules.gd:127`, `cultivation_rules.gd:682-689`), under-reporting `protector_tam_ma_saved` near `tam_ma_max`. *(Raw: `R6_N03:P3-1`.)* **Fix:** Use unclamped `resisted_tam_ma(gd, sheet, raw_gain)` for `unmit_gained` matching v1.
- **`RC602-P3-02` `[REGRESSION]` (`text/bilingual_address.rs:101-139`):** `row_defaults_for_lang` omits `speaker_female`, emitting male self/you pronouns on fallback kinship/sect rows (`Vi`/`Zh`). *(Raw: `R6_N04-11`.)* **Fix:** Add `speaker_female: bool` and select female/male variants on all 4 gendered rows.
- **`RC602-P3-03` `[PRE-EXISTING]` (`cultivation/rules.rs:249, 265`):** `breakthrough_talisman_bonus` defaults to `0.05` even on non-empty talisman tables lacking a breakthrough talisman (`cultivation_rules.gd:516` returns `0.0`), and `breakthrough_chance` omits `if next_er.is_none() { return 1.0 }` (`cultivation_rules.gd:427`). *(Raw: `R6_H03:P3-03`.)*
- **`RC602-P3-04` `[PRE-EXISTING]` (`character/traits.rs:133-143, 375-384`):** `held_traits` unconditionally appends legacy `person.traits` alongside `npc_traits` and emits `"Trait: {label}"` instead of v1 `KIND_LABELS`. *(Raw: `R6_H03:P3-04`; note `boon`/`cost` tiered-talent sub-claim is REJECTED — already parsed at `:211-216`.)*
- **`RC602-P3-05` `[PRE-EXISTING]` (`crafting/alchemy.rs:387`):** `plan_craft` clamps `output.tier` to `4` while `tier_from_price` returns `1..=6`. *(Raw: `R6_H04-12`.)*
- **`RC602-P3-06` `[PRE-EXISTING]` (`crafting/formations.rs:151-154`):** `upkeep_with_gp` computes negative `normal` if `cap_lv < 0`; clamp `(lv - cap_lv.max(0)).clamp(0, lv)`. *(Raw: `R6_H04-13`.)*
- **`RC602-P3-07` `[PRE-EXISTING]` (`crafting/herbs.rs:95-115, 260-272`):** `is_seed_allowed_at_realm` returns `true` for basic herbs even when `seed_rarity_by_realm` is empty (`herb_field.gd:63` returns `false`); document caller-applied Spirit Garden/`gp_age_mult` on `years_until`. *(Raw: `R6_H04-14`.)*
- **`RC602-P3-08` `[PRE-EXISTING]` (`items/slots.rs:45-50`):** `EquipConfig::from_game_data` iterates `base_slots` map directly instead of `gd.items_artifacts.base_slots_order`. *(Raw: `R6_H04-16`.)*
- **`RC602-P3-09` `[PRE-EXISTING]` (`interaction_rules/mod.rs:53-55`):** Legacy `band_rank` defaults unknown bands to `2` (`"neutral"`); deprecate in favor of `try_band_rank`. *(Raw: `R6_H04-17`.)*
- **`RC602-P3-10` `[PRE-EXISTING]` (`text/bilingual.rs:673-687`):** `pick_regional_rumour` omits `!r.id.is_empty()` guard (`dialogue_voice.gd:787`). *(Raw: `R6_H04-18`.)*
- **`RC602-P3-11` `[PRE-EXISTING]` (`text/tier2.rs:91-95, 132-136, 162-166`):** `Tier2Renderer` does not normalize locale tag aliases (`"en-US"`, `"vi-VN"`, `"zh"`) to canonical overlay keys (`"en"`, `"vi"`, `"zh_CN"`). *(Raw: `R6_H04-20`.)*

### Sub-Lane `2B` (`sim-combat`, 10 P3)
- **`RC602-P3-12` `[PRE-EXISTING]` (`engine/statuses_cleanse.rs:125-136`):** `cast_wards` evaluates `ModKeyId::CastWardDur` before deducting `s.qi -= cost; s.spent += cost;` (v1 `fight_engine.hpp:4903-4905` deducts Qi first). *(Raw: `R6_N05:F-06`.)*
- **`RC602-P3-13` `[PRE-EXISTING]` (`engine/statuses.rs:144`):** `add_stacks` uses `gmath::floor` instead of truncation toward zero (`as i64 as f64`, matching `fight_engine.hpp:4453`) for `ModKeyId::StackGrant`. *(Raw: `R6_N05:F-07`.)*
- **`RC602-P3-14` `[PRE-EXISTING]` (`compiler/library.rs:306`):** `library_from_game_data` hardcodes `node_cost_min_pct: -50.0` instead of reading `gd.crafting_diagrams.config["node_cost_min_pct"]`. *(Raw: `R6_N05:F-08`.)*
- **`RC602-P3-15` `[PRE-EXISTING]` (`types/profile.rs:51-77, 180`, `ranking_walk.rs:19`):** Unused inline 168-byte `NatalPatchState` carried on every `Profile` and ~2,000 `LadderData` rungs (~336 KB+ RSS waste); wrap as `Option<Box<NatalPatchState>>`. *(Raw: `R6_N05:F-09`.)*
- **`RC602-P3-16` `[PRE-EXISTING]` (`compiler/library_load.rs:43-46`):** `load_arts` unconditionally inserts `0.0` `cooldown` / `cost_share` from non-optional `CombatArtDef`, defeating `file_cooldown` (`3.0`) / `file_cost_share` (`0.05`) fallbacks when omitted. *(Raw: `R6_N05:F-10`.)*
- **`RC602-P3-17` `[PRE-EXISTING]` (`compiler/raw_expr.rs:623-628` vs `pack_action.rs:520-523`):** `RemoveArt::refund_qi_share` (`0.0` vs `0.30`) and `CopyFoeArt::dmg_mult` (`1.0` vs `0.7`) defaults diverge between raw and packed loaders (0/6 live effects affected). *(Raw: `R6_H05:F-08`.)*
- **`RC602-P3-18` `[PRE-EXISTING]` (`tribulation_settle.rs:126-132`):** `phu_bao_charges_left` returns initial charges instead of `-1` when `pb_used == 0` (`tribulation_runner.gd:489, 500-512`). *(Raw: `R6_H05:F-06`.)*
- **`RC602-P3-19` `[PRE-EXISTING]` (`tribulation.rs:421-438`):** Fallback sanctuary scale (`1.0 / sanctuary_prep_mult`) omits `sanctuary_m_eff_floor` when `wave_raw_m_eff` is omitted. *(Raw: `R6_H05:F-07`.)*
- **`RC602-P3-20` `[PRE-EXISTING]` (`tribulation.rs:483-496`):** `slotted_fired` keyed solely by `art_id` collapses distinct slots sharing an `art_id` (key by `(art_id, free_slot, slot)` or document parity with `tribulation_runner.gd:832-842`). *(Raw: `R6_H05:F-09`.)*
- **`RC602-P3-21` `[PRE-EXISTING]` (`compiler/constants.rs:61-67`, `engine/init_log.rs:163`, `engine/pulse.rs:320,349`, `engine/clock_moves.rs:70,153`, `engine/talismans_pb.rs:69-391`):** Remaining avoidable `.clone()` allocations in compiler & cold/warm engine helpers. *(Raw: `R6_H05:F-10`.)*

---

## Rejected False Positives & Oracle Corrections (`1` Full FP + `2` Rejected Sub-Claims)

| ID | Raw Finding | Location | Verdict & Line-Level Proof |
|---|---|---|---|
| **`FP-01`** | `R6_H04-15` | `sim-rules/src/crafting/talismans.rs:146-158` | **REJECTED (Exact v1 Oracle Parity):** `if min_raw <= 1.0 { min_raw * 100.0 } else { min_raw }` matches v1 `src/gameplay/crafting/talismans.gd:336` (`min_raw * 100.0 if min_raw <= 1.0 else min_raw`) byte-for-byte, intentionally supporting both fraction (`0.05..0.95`) and percent (`5..95`) configs. |
| **Sub-Claim Rejected #1** | `R6_H04-04` *(code half)* | `sim-rules/src/crafting/alchemy.rs:323-327` | **REJECTED (Exact v1 Oracle Parity — DO NOT EDIT `alchemy.rs:323`):** Per v1 `alchemy.gd:75-78, 391-395` & `great_projects_perks.gd:1077-1085`, `dan_lo`'s `craft_divider_pts` is a fee-free `per_stage` passive that ALWAYS applies when `kiln.active`, unlike `refinery.rs` (confirmed in Round 5 `RC5_02`). Only the vacuous test half in `rules_crafting_tests.rs:138-193` is valid (merged into `RC602-P2-11`). |
| **Sub-Claim Rejected #2** | `R6_H03:P3-04` *(talent half)* | `sim-rules/src/character/traits.rs:211-216` | **REJECTED (Factually False):** `effects_from_game_data` ALREADY parses both `tv.get("boon")` (`:211-213`) and `tv.get("cost")` (`:214-216`) on tiered talents. Only the legacy `person.traits` / label sub-claims remain in `RC602-P3-04`. |

---

## Mandatory Regression Test Spec (Every P0 & P1 Root Cause)

All `2A` tests go into new `v2/crates/sim-rules/tests/rules_wave13_tests.rs`; all `2B` tests go into new `v2/crates/sim-combat/tests/combat_wave13_tests.rs` (keeping existing test files comfortably `<= 780` LOC).

| Root Cause | Test File & Function Name | Exact Deterministic Inputs & Required Assertions |
|---|---|---|
| **`RC602-P0-01`** (`2B`) | `sim-combat/tests/combat_wave13_tests.rs::raw_expr_live_aliases_and_counter_dur` | Load real `GameData` + `compile_library`. Compile & run fights with: (1) `Arcane Gate Blink` (`status.target: "own"`) -> assert caster receives `veiled` (NOT opponent); (2) `Absolute Backlash Decree` (`free_hit.c_trig: 0.4`) -> assert `c == 0.4` and `dealt > control_dealt`; (3) `Answered Prayer` (`shield.pct_max: 15`, counter `nguyen_vong_ans.dur: 6.0`) -> assert non-zero shield soak AND `each_for == 6.0` (expires after `6s`); (4) `Absolute Scales` (`heal.pct_max: 4`), `After-Ring` (`gain_qi.pct_max: 1.5`), `Backlash of Excess` (`return_damage.pct: 18`), `Celestial Pivot Protection` (`refuse_down.heal_share: 0.05`) -> assert non-zero compiled `share > 0.0`; (5) `Concussive Shockwave` (`status.for: 4`) -> assert `dur_mode == 2 && dur == 4.0`; (6) `Eternal Nether Pyre` (`mod.for: "art"`) -> assert `mod_filt.kind == CtxKind::Art && mod_dur == 0.0`. |
| **`RC602-P1-01`** (`2A`) | `sim-rules/tests/rules_wave13_tests.rs::set_bonus_retains_artifact_attack_pct` | Load real `GameData`. Call `items::sets::active_mod_sources(&gd, &["tb-furnace-apron".into(), "tb-red-gold-furnace-sword".into()], false)`. Assert an entry with `stat == "artifact_attack_pct"` and `(value - 6.0).abs() < 1e-9` AND `khi_huyet_pct == 6.0` are emitted, while individual `items::stats::lines` still excludes `ARTIFACT_LOCAL_STATS`. |
| **`RC602-P1-02`** (`2A`) | `sim-rules/tests/rules_wave13_tests.rs::dialogue_sect_key_vs_display_name` | Author/load a `world_flag_lines` or `regional_rumours` entry gated on `sect_key: "tuyet_van_tong"` containing `"{sect}"`. Pass `DialogueRenderReq { speaker_sect: "tuyet_van_tong", .. }` + `DialogueExtras { speaker_sect_name: "Tuyết Vân Tông", .. }`. Assert line matches the sect-gated bucket (`source_tier != "lines"`), contains `"Tuyết Vân Tông"`, and does NOT contain `"tuyet_van_tong"`. |
| **`RC602-P1-03`** (`2A`) | `sim-rules/tests/rules_wave13_tests.rs::plan_refine_temper_b_reattune_and_tier_raise_guards` | Using real `GameData` + empty `GameData`: (1) `OP_TEMPER_B` T0 Grade 2 (`tier_ceil = 2`) -> refused `"grade_cap_reached"`; (2) `OP_TEMPER_B` T2 Grade 2 with `skill_level = 0, avg_rarity = 0.0` (`grade_cap < 3`) -> refused `"grade_cap_reached"`; (3) `OP_TEMPER_B` T2 Grade 1 with high skill -> approved with `output_item_spec.grade == 2` (`req.grade + 1`); (4) `OP_REATTUNE_ART` Grade 2 -> refused `"grade_too_low"`, Grade 3 -> approved; (5) `OP_TIER_RAISE` `from_tier: 3, tier: 0` and `from_tier: 0, tier: 3` -> refused `"invalid_tier"`; (6) `realm_index: Some(1), tier: 2` -> refused `"realm_too_low"`; (7) `grade_cap(&GameData::default(), 2, 10, 3.0, 0.0) == 4` (non-zero default `grades_max`). |
| **`RC602-P1-04`** (`2A`) | `sim-rules/tests/rules_wave13_tests.rs::plan_draw_realm_pattern_and_phu_bao_art_validation` | Load real `GameData`. (1) `suc_dia` with `known_pattern: Some(false)` -> refused `"pattern_required"`; `Some(true)` -> approved; (2) Scaled talisman `tier: 3` with `realm_index: Some(1)` -> refused `"realm_too_low"`; (3) `is_phu_bao: true` with nonexistent `"fire_talisman"` -> refused `"unknown_talisman"`; (4) `is_phu_bao: true` with real fire combat art ID and `tier: -1` -> approved at `tier == 2` with `output_item_spec.element == "hoa"`. |
| **`RC602-P1-05`** (`2A`) | `sim-rules/tests/rules_wave13_tests.rs::dialogue_en_pseudo_preserves_dynamic_tokens` | Render a template `"Hello {npc}, greetings from {sect} and {spouse}."` under `locale = "en_PSEUDO"` with `npc_name: "Han Li"`, `speaker_sect_name: "Azure Cloud"`, `spouse_name: "Nangong Wan"`. Assert output starts with `"««"`, ends with `"»»"`, contains verbatim `"Han Li"`, `"Azure Cloud"`, and `"Nangong Wan"`, and transforms static words (`"Hello"`/`"greetings"`). |
| **`RC602-P1-06`** (`2A`) | `sim-rules/tests/rules_wave13_tests.rs::prose_overlay_real_assets_tick_duel_and_nine_families` | Load real `assets/data/l10n/{en,vi}/prose_composer.json`. Render `"tick_duel_kill"` (no `core` slot) + all 9 families (`tie_end` `divorced`/`sworn`, `coloc_bond` `ket_nghia`, `coloc_duel` `lethal="true"`, `milestone_outcome` `alchemy_setback`/`usurped`, `sect_schism` with `other_sect`, `sect_succession` vacant/coup, `great_power_shift` `hegemon_changed`/`entered_top6`, `ruin_formed` `already_ruined`, `arc_fallback` `actor_possessed`). Assert zero `"[tick_duel_kill]"` leaks, zero unexpanded `{tokens}`, and distinct non-`default` cores across EN & VI. |
| **`RC602-P1-07`** (`2B`) | `sim-combat/tests/combat_wave13_tests.rs::packed_and_state_bool_modifiers_decode_to_one` | Construct packed profile JSON with `VerbId::Mod` `{"sure_crit": true, "ignore_block": true, "unmoved": false}`, raw/packed `StateDef` with `mods: {"untargetable": true, "status_immune": false}`, and `prep_choices` JSON with `option_mods`/`per_pick_mods` `{"no_evade": true}`. Assert `unpack_profile_json`, `compile_raw_state`, and `unpack_constants_json` decode `true -> 1.0` and `false -> 0.0` (exact `1e-12`). |
| **`RC602-P1-08`** (`2B`) | `sim-combat/tests/combat_wave13_tests.rs::apply_wshields_fires_shield_broken_before_mutations_and_guards_bounds` | Build fighter with a standing `wshield` (`size = 0.05`) and a `ShieldBroken` listener that checks pre-update state / triggers `sweep_wards` or modifies shields. Verify (1) `EventId::ShieldBroken` fires immediately upon `w.left <= 1e-9` before `quiet_since` update (matching `defence_path.hpp:374-388`), and (2) shrinking `wshields` during `ShieldBroken` does not panic on subsequent iterations. |

---

## Tight-LOC Split Watchlist (`<= 780` Rust Hard Ceiling)

Static measurement across all `56` `.rs` files in `sim-rules` (`0` CRLF, max `768`) and all `63` `.rs` files in `sim-combat` (`0` CRLF, max `776`):

| File | Current LOC | Headroom (`780 - LOC`) | Wave 13 Sub-Lane & Touched By | Risk & Mandatory Split / Budget Action |
|---|---:|---:|---|---|
| `sim-combat/src/compiler/sim_build.rs` | **`776`** | **`4`** | `2B` (`RC602-P2-15`) | **CRITICAL:** Call shared `validate_art_bounds(...)` placed in `raw_art.rs` (`572` LOC) so net delta in `sim_build.rs` is `<= +2` LOC (`<= 778`). Do NOT inline validation logic here. |
| `sim-rules/src/dao/side_tree.rs` | `768` | `12` | `2A` (untouched) | Hold untouched in Wave 13. |
| `sim-rules/src/character/stat_sheet.rs` | `762` | `18` | `2A` (untouched) | Hold untouched in Wave 13. |
| `sim-combat/src/engine/pulse.rs` | **`762`** | **`18`** | `2B` (`RC602-P2-13`, `RC602-P3-21`) | **HIGH:** Index-based `pulse_expiries`/`pulse_cleanse_ward` + clone cleanup must stay net `<= +10` LOC (`<= 772`), or extract `pulse_expiries` into `engine/pulse_expiries.rs`. |
| `sim-rules/src/dao/tree.rs` | `758` | `22` | `2A` (untouched) | Hold untouched in Wave 13. |
| `sim-rules/src/dao/way.rs` | `747` | `33` | `2A` (untouched) | Hold untouched in Wave 13. |
| `sim-combat/src/compiler/build_finalize.rs` | `747` | `33` | `2B` (untouched) | Hold untouched in Wave 13. |
| `sim-combat/src/effects/actions_advanced.rs` | `746` | `34` | `2B` (untouched) | Hold untouched in Wave 13. |
| `sim-rules/src/character/stat_sheet_phases.rs` | `732` | `48` | `2A` (untouched) | Hold untouched in Wave 13. |
| `sim-combat/src/compiler/library.rs` | `715` | `65` | `2B` (`RC602-P3-14`) | Safe (`+6` LOC -> `721`). |
| `sim-rules/src/cultivation/cong_phap.rs` | `713` | `67` | `2A` (`RC602-P2-03`) | Watch (`+25..35` LOC -> `~748`). Keep `_with_gd` wrappers thin. |
| `sim-rules/src/text/prose_overlay.rs` | **`706`** | **`74`** | `2A` (`RC602-P1-06`, `RC602-P2-04`, `RC602-P2-05`) | **WILL OVERFLOW IF IN-PLACE!** Extract `core_from_bank` + cause inference into new `sim-rules/src/text/prose_core_select.rs`, reducing `prose_overlay.rs` to `~620` LOC. |
| `sim-rules/src/text/bilingual.rs` | **`701`** | **`79`** | `2A` (`RC602-P1-02`, `RC602-P1-05`, `RC602-P2-07`, `RC602-P3-10`) | Watch (`~+25` LOC -> `~726`). If `> 750`, move `pick_regional_rumour` / `build_tokens` into `bilingual_address.rs` (`333` LOC). |
| `sim-combat/src/compiler/constants.rs` | `697` | `83` | `2B` (`RC602-P1-07`, `RC602-P3-21`) | Safe (net `-3` LOC -> `~694`). |
| `sim-rules/tests/rules_core_tests.rs` | `696` | `84` | `2A` (`RC602-P2-11`) | Do NOT grow past `740`; put Wave 13 tests in `tests/rules_wave13_tests.rs`. |
| `sim-combat/src/engine/statuses.rs` | `691` | `89` | `2B` (`RC602-P3-13`) | Safe (`0` LOC delta). |
| `sim-rules/tests/rules_crafting_tests.rs` | **`689`** | **`91`** | `2A` (`RC602-P2-11`) | **WILL OVERFLOW IF ALL NEW TESTS APPENDED!** Fix vacuous test in place (`~+10` LOC), put all new Wave 13 tests in `tests/rules_wave13_tests.rs`. |
| `sim-rules/src/dao/mastery.rs` | `683` | `97` | `2A` (`RC602-P2-01`) | Safe (`+12` LOC -> `~695`). |
| `sim-combat/tests/combat_mechanics_ranking_oracle.rs` | `674` | `106` | `2B` | Put new Wave 13 tests in `tests/combat_wave13_tests.rs`. |
| `sim-rules/src/text/tier2.rs` | `653` | `127` | `2A` (`RC602-P2-10`, `RC602-P3-11`) | Safe (`+20` LOC -> `~673`). |
| `sim-combat/src/compiler/raw_expr.rs` | **`637`** | **`143`** | `2B` (`RC602-P0-01`, `RC602-P3-17`) | Watch (`+55..80` LOC -> `~715`). Extract numeric/share alias helpers into `pack_expr.rs` (`549` LOC) so `raw_expr.rs` stays `<= 710` LOC. |

---

## Cross-Crate Handoffs (`34` Verified Caller-Only Defects: `5` P0, `20` P1, `6` P2, `3` P3)

> **Routing Notice:** Zero files below belong to Wave 13 sub-lanes `2A` (`sim-rules`) or `2B` (`sim-combat`). Every item was verified line-by-line against live code and is routed cleanly to `RC6_03` (`sim-world`) or `RC6_05` (`sim-session`).

### Cross-Crate P0 (`5` — all `5` `[REGRESSION]`)
- **`XHANDOFF-P0-01` `[sim-world]` `[REGRESSION]`** — Live NPC Dao Do allocation passes `has_build_arts` into `AllocProfile::npc_default(_, has_initial_keystone)` (inverting `PROF_BOOST_SYNERGY_KS`) and never populates `AllocProfile`, leaving all 48 `KS_NEVER_GREEDY` guards dead on live NPCs (`v2/crates/sim-world/src/build_gen/generator.rs:142-156`, `mod.rs:51-61`). *(Raw: `R6_N03:P0-1`.)*
- **`XHANDOFF-P0-02` `[sim-session]` `[REGRESSION]`** — 4-way `SetFightPrep` storage disconnect: `observer.rs:639-706` writes `diag.*_talisman` without `validate_fight_prep`, `views/fight.rs:156-157` hardcodes `None`, `fight_compile_talismans.rs:334-385` reads `extras["offense_prep"|"defense_prep"]`, and `turn_cult_trib.rs:402-415` reads `extras["fight_prep"]`. *(Raw: `R6_X02:P0-01`.)*
- **`XHANDOFF-P0-03` `[sim-session]` `[REGRESSION]`** — Ward talisman shield HP inflated `2.587x`: `fight_compile_talismans.rs:107-113` reads nonexistent `gd.combat_engine.k["ward_ref"]` (fallback `1.0`) instead of `gd.combat_library_meta.constants["w_ref"]` (`2.587`). *(Raw: `R6_X02:P0-04`.)*
- **`XHANDOFF-P0-04` `[sim-session]` `[REGRESSION]`** — Phù Bảo sealing (`refining_sealing.rs:146-245, 424-518`) seals a slip talisman instead of a known art, sets `kind = "phu_bao"`, never writes `sealed_art_id`/`sealed_element`/`sealed_l4_pts` (breaking `fight_compile_phu_bao.rs:89-138`), skips exhaustion/pattern gates, and drops `calligrapher_fail_refund`. *(Raw: `R6_X02:P0-05`.)*
- **`XHANDOFF-P0-05` `[sim-session]` `[REGRESSION]`** — Armed `utility_talisman:breakthrough` (`pha_canh`) double-stacks with `apply_talisman`, is never consumed or cleared when `use_talisman == false` (infinite free +5pp exploit), and mismatches `resolve_attempt` overflow mitigation (`turn_cult.rs:323-336, 372-412, 429-456`, `refining_talisman_ops.rs:368-475`). *(Raw: `R6_X02:P0-06`, merged `R6_N03:P1-1`, `R6_H03:P1-07`, `R6_X03:X03-05`.)*

### Cross-Crate P1 (`20` — `11` `[REGRESSION]`, `9` `[PRE-EXISTING]`)
- **`XHANDOFF-P1-01` `[sim-session]` `[PRE-EXISTING]`** — Double-counted and location-unbounded home formation density (`tu_linh` summed in `helpers_player.rs:41-96` AND `StatSheet` Phase 3) plus `land_match_mult` hardcoded to `1.0` (`ticker/helpers.rs:165-175`, `views/character.rs:367`). *(Raw: `R6_N03:P1-2`.)*
- **`XHANDOFF-P1-02` `[sim-session]` `[PRE-EXISTING]`** — `meditate_heart_demon` (`actions/turn_cult.rs:615-658`) spends `0` seasons instead of `1` and hijacks F7 interaction counter `person.heart_demon_used`. *(Raw: `R6_N03:P1-3`.)*
- **`XHANDOFF-P1-03` `[sim-session]` `[REGRESSION]`** — Cap #7 (`age_mult`: `0.85` vs `0.75` + ignores `cd_warmup` / `at_home`) and Cap #8 (`rate_mult`: `0.35` vs `0.50`) hardcoded wrong constants (`ticker/helpers.rs:66, 171, 177, 224`). *(Raw: `R6_N03:P1-4`, merged `R6_H03:P1-01`, `R6_H03:P1-02`.)*
- **`XHANDOFF-P1-04` `[sim-session]` `[PRE-EXISTING]`** — Cap #22 (`q_desperate`) and Cap #23 (`q_retry` / `burn_cost`) implemented in `sim-rules/src/cultivation/attempt.rs` but never wired in `actions/turn_cult.rs:403-482`. *(Raw: `R6_N03:P1-5`, merged `R6_H03:P1-03`, `R6_X02:P1-05`.)*
- **`XHANDOFF-P1-05` `[sim-world]` `[REGRESSION]`** — `way_points_spent_from_record` (`build_gen/generator_cache.rs:344-372`) counts `1` point per Way node instead of `dao_node_cost` (`2`), over-granting unspent Dao Do points. *(Raw: `R6_N03:P1-6`.)*
- **`XHANDOFF-P1-06` `[sim-session]` `[PRE-EXISTING]`** — *Sun That Never Sets* per-season `+1 dao_tam` gain (`sun_dao_tam_realm_gained`) not implemented in `mortal_pre_tick` (`ticker/helpers.rs:170-189`). *(Raw: `R6_H03:P1-04`.)*
- **`XHANDOFF-P1-07` `[sim-session]` `[REGRESSION]`** — `SheetContext::dormant_formations` never populated in `views/fight_compile_sheet.rs:485-545` (dormant formations continue granting 100% Phase 3 stats). *(Raw: `R6_H03:P1-05`, merged `R6_N03:P3-2`.)*
- **`XHANDOFF-P1-08` `[sim-session]` `[REGRESSION]`** — `tinh_that_fee` burned before `run_tribulation_step` is not refunded on compile-error rollback (`turn_cult.rs:419-424, 474-482`), and `attempt_ascension_inner` omits pending-event lock & pavilion fee charge (`turn_cult_trib.rs:258-264, 581-635`). *(Raw: `R6_H03:P1-06`, merged `R6_X02:P2-03`, `R6_X03:X03-24`.)*
- **`XHANDOFF-P1-09` `[sim-session]` `[REGRESSION]`** — `worldgen_history.rs:482-495` calls `allocate_npc_masteries_scored` without `focus`, `has_companions`, `existing_masteries`, or `peak_realm`. *(Raw: `R6_H03:P1-08`.)*
- **`XHANDOFF-P1-10` `[sim-session]` `[REGRESSION]`** — Phù Bảo armed/latch contradiction blocks firing in tribulation (`blind_auto` ANDed into foreseen tribulation; `fight_compile_phu_bao.rs:186` ignores typed `pb_item.blind_auto_arm`) and burned Phù Bảo is left slotted/undeleted (`turn_cult_trib.rs:341-356, 451-458`). *(Raw: `R6_X02:P1-01`.)*
- **`XHANDOFF-P1-11` `[sim-session]` `[REGRESSION]`** — `turn_cult_trib.rs:384-391, 416-436` hardcodes `fight_stock_cap = 3` and reads unwritten `extras["sanctuary_bonus_rest_pulses"]` instead of calling `sanctuary_bonus_rest_pulses`. *(Raw: `R6_X02:P1-02`.)*
- **`XHANDOFF-P1-12` `[sim-session]` `[REGRESSION]`** — Combat-belt pill quality reads `it.grade` instead of typed `it.quality` (always `0`, losing +15%/+30%/+45% scaling), `fight_compile.rs:585-600` leaks belt pills into rankings/blind fights, and `turn_cult_manuals.rs:274` ignores typed `it.adapted_copy`. *(Raw: `R6_X02:P1-03`, merged `R6_X03:X03-13`.)*
- **`XHANDOFF-P1-13` `[sim-session]` `[REGRESSION]`** — `fight_compile_extra.rs:444-516` and `fight_compile.rs` drop `life.carried_ground_share`, held-effect `diagram_always`, `prep_choices`, `alt_arts`, and `stored_jade_art`. *(Raw: `R6_X02:P1-04`.)*
- **`XHANDOFF-P1-14` `[sim-session]` `[PRE-EXISTING]`** — `economy_craft.rs:64, 212-215, 242-286` bypasses `sim-rules/src/crafting/alchemy.rs` (hardcoded margin quality, no 1-level stretch, `dan_lo` breakthrough strip, missing `alchemy_yield`/crit/Cap #11/XP). *(Raw: `R6_X02:P1-06`.)*
- **`XHANDOFF-P1-15` `[sim-session]` `[PRE-EXISTING]`** — Refining handlers (`refining.rs`, `refining_quotes.rs`, `refining_talisman.rs`) bypass `sim-rules/src/crafting/refinery*.rs` (`custom_forge` always Grade 0 + hardcoded stats, unbound `dan_lo` violation, stretch rejected, wrong `OP_REATTUNE_ART` op/fuel/time). *(Raw: `R6_X02:P1-07`.)*
- **`XHANDOFF-P1-16` `[sim-session]` `[PRE-EXISTING]`** — Spirit Beast & Colony seam broken across feed core (`"beast_core"` matches 0 live items), hatch (`linh_can` unset, missing slot/realm gates), advance (bypasses `advance_tu_vi`), natal bond key mismatch, and uncapped active toggle (`beasts_colonies.rs`, `economy_herbs.rs:306-328`, `fight_companions.rs`). *(Raw: `R6_X02:P1-08`.)*
- **`XHANDOFF-P1-17` `[sim-session]` `[REGRESSION]`** — `views/dao.rs:408-409, 474-475` hardcodes `free_remaining: 0` and `free_available: free_spent` on every `DaoSideTreeDto`. *(Raw: `R6_X02:P1-09`, merged `R6_N03:P2-5`.)*
- **`XHANDOFF-P1-18` `[sim-world]` `[PRE-EXISTING]`** — Item side-tree shared points permanently leaked on barter & market ownership transfer (`barter.rs`, `outbound.rs::release_outbound_refs` omit `refund_item_tree`; `reconcile_orphaned_item_trees` unwired). *(Raw: `R6_X02:P1-10`.)*
- **`XHANDOFF-P1-19` `[sim-session]` `[PRE-EXISTING]`** — `RunTurnVerb` ignores `season_time_used` (free double-season AP) & `exec_draw_talisman_turn_verb` bypasses `sim_rules::crafting::talismans` (`host_commands.rs:512-672`, `ticker/turn_verbs.rs:480-570`), enabling zero-material spirit-stone arbitrage. *(Raw: `R6_X03:X03-09`.)*
- **`XHANDOFF-P1-20` `[sim-session/sim-world]` `[REGRESSION]`** — `ticker/mod.rs:448` calls `run_s2_people` (`gd_opt = None`, bypassing `sim-rules` `level_for_stage` & `credit_level_peak_tree_points`) instead of `run_s2_people_with_gd`, and `s2_people.rs:248-398` ignores `_player_id` for beasts & omits `snap_*` death decrements. *(Raw: `R6_X03:X03-12`.)*

### Cross-Crate P2 (`6` — `4` `[REGRESSION]`, `2` `[PRE-EXISTING]`)
- **`XHANDOFF-P2-01` `[sim-session]` `[REGRESSION]`** — `actions/dao.rs:620` passes `&manuals.tags` instead of `&manuals.tech_kinds` to `way_meets_requirement_with_techs`, and `turn_cult_treasures.rs:622` passes empty `tech_kinds`. *(Raw: `R6_N03:P2-2`, merged `R6_H03:P2-01`, `R6_H03:P2-03`, `R6_X02:P2-01`.)*
- **`XHANDOFF-P2-02` `[sim-world]` `[REGRESSION]`** — `build_gen/generator.rs:182, 187` treats `Some(Value::Array([]))` `insect_colonies` as `has_companions = true` and passes `realm_index` instead of `peak_realm` to `allocate_npc_masteries_scored`. *(Raw: `R6_N03:P2-3`, merged `R6_N03:P2-4`, `R6_H03:P2-04`.)*
- **`XHANDOFF-P2-03` `[sim-session]` `[PRE-EXISTING]`** — `views/dao_helpers.rs:144-254` (`build_signals_from_person`) diverges from v1 `DaoWay._extract_build_signals` (omits Dao Do tree, companions, formations, craft skills; feeds raw roots into Slot 1). *(Raw: `R6_N03:P2-6`.)*
- **`XHANDOFF-P2-04` `[sim-session]` `[PRE-EXISTING]`** — `actions/dao_helpers.rs:15-42` (`consume_respec_pills`) does not sort `tay_mach_dan` stacks by `ItemId` before consuming (`dao_do_tree.gd:821-823`). *(Raw: `R6_H03:P2-05`.)*
- **`XHANDOFF-P2-05` `[sim-session]` `[REGRESSION]`** — `op_set_talisman_guard` (`refining_talisman_ops.rs:350-365`) overwrites combat talisman slot `0` guard when targeting a Phù Bảo or non-zero slot by `item_id`. *(Raw: `R6_X02:P2-02`.)*
- **`XHANDOFF-P2-06` `[sim-session]` `[REGRESSION]`** — `economy_herbs.rs:84, 108, 173, 212-227` bypasses `sim-rules/src/crafting/herbs.rs` & `field_plots` (hardcoded plot/rarity caps, missing Cap #14 remote harvest & `origin_market`, blocks early harvest). *(Raw: `R6_X02:P2-04`.)*

### Cross-Crate P3 (`3` — `0` `[REGRESSION]`, `3` `[PRE-EXISTING]`)
- **`XHANDOFF-P3-01` `[sim-session]` `[PRE-EXISTING]`** — Stale `linh_luc_base` fallback `[100, 400, 1600, 6400, 25600]` duplicated in `views/character.rs:312-334` instead of calling `sim_rules::character::rules::linh_luc`. *(Raw: `R6_H03:P3-01`.)*
- **`XHANDOFF-P3-02` `[sim-session]` `[PRE-EXISTING]`** — Redundant hardcoded `DaoDoGraph::rival_cap_conflict` check in `actions/dao.rs:124` (after `plan_allocate` already enforced `rival_cap_conflict_gd`). *(Raw: `R6_H03:P3-02`.)*
- **`XHANDOFF-P3-03` `[sim-session]` `[PRE-EXISTING]`** — `LINH_CAN_ROWS` (`views/character.rs:400-405`) hides active Dao Do road purity on unowned elements. *(Raw: `R6_H03:P3-05`.)*

---

## Complete 114-Item Raw Finding Disposition Ledger

| Report | Raw ID | Raw Sev | Disposition | Target ID | Target Sev | Lane / Crate | Tag |
|---|---|---|---|---|---|---|---|
| `R6_N03` | `P0-1` | `P0` | Cross-Crate Handoff | `XHANDOFF-P0-01` | `P0` | `sim-world` | `[REGRESSION]` |
| `R6_N03` | `P1-1` | `P1` | Duplicate Merged | `XHANDOFF-P0-05` | `P0` | `sim-session` | `[REGRESSION]` |
| `R6_N03` | `P1-2` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-01` | `P1` | `sim-session` | `[PRE-EXISTING]` |
| `R6_N03` | `P1-3` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-02` | `P1` | `sim-session` | `[PRE-EXISTING]` |
| `R6_N03` | `P1-4` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-03` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_N03` | `P1-5` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-04` | `P1` | `sim-session` | `[PRE-EXISTING]` |
| `R6_N03` | `P1-6` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-05` | `P1` | `sim-world` | `[REGRESSION]` |
| `R6_N03` | `P2-1` | `P2` | In-Lane Root Cause | `RC602-P2-01` | `P2` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_N03` | `P2-2` | `P2` | Cross-Crate Handoff | `XHANDOFF-P2-01` | `P2` | `sim-session` | `[REGRESSION]` |
| `R6_N03` | `P2-3` | `P2` | Cross-Crate Handoff | `XHANDOFF-P2-02` | `P2` | `sim-world` | `[REGRESSION]` |
| `R6_N03` | `P2-4` | `P2` | Duplicate Merged | `XHANDOFF-P2-02` | `P2` | `sim-world` | `[REGRESSION]` |
| `R6_N03` | `P2-5` | `P2` | Duplicate Merged | `XHANDOFF-P1-17` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_N03` | `P2-6` | `P2` | Cross-Crate Handoff | `XHANDOFF-P2-03` | `P2` | `sim-session` | `[PRE-EXISTING]` |
| `R6_N03` | `P2-7` | `P2` | In-Lane Root Cause | `RC602-P2-03` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_N03` | `P3-1` | `P3` | In-Lane Root Cause | `RC602-P3-01` | `P3` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_N03` | `P3-2` | `P3` | Duplicate Merged | `XHANDOFF-P1-07` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_H03` | `P1-01` | `P1` | Duplicate Merged | `XHANDOFF-P1-03` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_H03` | `P1-02` | `P1` | Duplicate Merged | `XHANDOFF-P1-03` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_H03` | `P1-03` | `P1` | Duplicate Merged | `XHANDOFF-P1-04` | `P1` | `sim-session` | `[PRE-EXISTING]` |
| `R6_H03` | `P1-04` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-06` | `P1` | `sim-session` | `[PRE-EXISTING]` |
| `R6_H03` | `P1-05` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-07` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_H03` | `P1-06` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-08` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_H03` | `P1-07` | `P1` | Duplicate Merged | `XHANDOFF-P0-05` | `P0` | `sim-session` | `[REGRESSION]` |
| `R6_H03` | `P1-08` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-09` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_H03` | `P2-01` | `P2` | Duplicate Merged | `XHANDOFF-P2-01` | `P2` | `sim-session` | `[REGRESSION]` |
| `R6_H03` | `P2-02` | `P2` | In-Lane Root Cause | `RC602-P2-02` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H03` | `P2-03` | `P2` | Duplicate Merged | `XHANDOFF-P2-01` | `P2` | `sim-session` | `[REGRESSION]` |
| `R6_H03` | `P2-04` | `P2` | Duplicate Merged | `XHANDOFF-P2-02` | `P2` | `sim-world` | `[REGRESSION]` |
| `R6_H03` | `P2-05` | `P2` | Cross-Crate Handoff | `XHANDOFF-P2-04` | `P2` | `sim-session` | `[PRE-EXISTING]` |
| `R6_H03` | `P2-06` | `P2` | Duplicate Merged | `RC602-P2-03` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H03` | `P2-07` | `P2` | In-Lane Root Cause | `RC602-P2-11` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H03` | `P3-01` | `P3` | Cross-Crate Handoff | `XHANDOFF-P3-01` | `P3` | `sim-session` | `[PRE-EXISTING]` |
| `R6_H03` | `P3-02` | `P3` | Cross-Crate Handoff | `XHANDOFF-P3-02` | `P3` | `sim-session` | `[PRE-EXISTING]` |
| `R6_H03` | `P3-03` | `P3` | In-Lane Root Cause | `RC602-P3-03` | `P3` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H03` | `P3-04` | `P3` | In-Lane Root Cause (`boon`/`cost` sub-claim Rejected) | `RC602-P3-04` | `P3` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H03` | `P3-05` | `P3` | Cross-Crate Handoff | `XHANDOFF-P3-03` | `P3` | `sim-session` | `[PRE-EXISTING]` |
| `R6_N04` | `R6-N04-01` | `P1` | In-Lane Root Cause | `RC602-P1-01` | `P1` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_N04` | `R6-N04-02` | `P1` | In-Lane Root Cause | `RC602-P1-02` | `P1` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_N04` | `R6-N04-03` | `P1` | In-Lane Root Cause | `RC602-P1-03` | `P1` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_N04` | `R6-N04-04` | `P1` | In-Lane Root Cause | `RC602-P1-05` | `P1` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_N04` | `R6-N04-05` | `P1` | In-Lane Root Cause | `RC602-P1-06` | `P1` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_N04` | `R6-N04-06` | `P2` | In-Lane Root Cause | `RC602-P2-04` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_N04` | `R6-N04-07` | `P2` | In-Lane Root Cause | `RC602-P2-05` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_N04` | `R6-N04-08` | `P2` | In-Lane Root Cause | `RC602-P2-06` | `P2` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_N04` | `R6-N04-09` | `P2` | Duplicate Merged | `RC602-P1-04` | `P1` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_N04` | `R6-N04-10` | `P2` | In-Lane Root Cause | `RC602-P2-07` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_N04` | `R6-N04-11` | `P3` | In-Lane Root Cause | `RC602-P3-02` | `P3` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_N04` | `R6-N04-12` | `P3` | Duplicate Merged | `RC602-P2-11` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H04` | `R6-H04-01` | `P1` | In-Lane Root Cause | `RC602-P1-04` | `P1` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-02` | `P1` | Duplicate Merged | `RC602-P1-03` | `P1` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H04` | `R6-H04-03` | `P1` | Duplicate Merged | `RC602-P1-06` | `P1` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H04` | `R6-H04-04` | `P2` | Duplicate Merged (`alchemy.rs:323` sub-claim Rejected) | `RC602-P2-11` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H04` | `R6-H04-05` | `P2` | In-Lane Root Cause | `RC602-P2-08` | `P2` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-06` | `P2` | In-Lane Root Cause | `RC602-P2-09` | `P2` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-07` | `P2` | Duplicate Merged | `RC602-P1-04` | `P1` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-08` | `P2` | In-Lane Root Cause | `RC602-P2-10` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H04` | `R6-H04-09` | `P2` | Duplicate Merged | `RC602-P2-05` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H04` | `R6-H04-10` | `P2` | Duplicate Merged | `RC602-P2-07` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H04` | `R6-H04-11` | `P2` | Duplicate Merged | `RC602-P2-11` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H04` | `R6-H04-12` | `P3` | In-Lane Root Cause | `RC602-P3-05` | `P3` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-13` | `P3` | In-Lane Root Cause | `RC602-P3-06` | `P3` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-14` | `P3` | In-Lane Root Cause | `RC602-P3-07` | `P3` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-15` | `P3` | False Positive | `FP-01` | `P3` | Rejected | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-16` | `P3` | In-Lane Root Cause | `RC602-P3-08` | `P3` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-17` | `P3` | In-Lane Root Cause | `RC602-P3-09` | `P3` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-18` | `P3` | In-Lane Root Cause | `RC602-P3-10` | `P3` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_H04` | `R6-H04-19` | `P3` | Duplicate Merged | `RC602-P2-05` | `P2` | `2A` (`sim-rules`) | `[REGRESSION]` |
| `R6_H04` | `R6-H04-20` | `P3` | In-Lane Root Cause | `RC602-P3-11` | `P3` | `2A` (`sim-rules`) | `[PRE-EXISTING]` |
| `R6_N05` | `F-01` | `P1` | In-Lane Root Cause | `RC602-P1-07` | `P1` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_N05` | `F-02` | `P2` | In-Lane Root Cause | `RC602-P2-12` | `P2` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_N05` | `F-03` | `P2` | In-Lane Root Cause | `RC602-P2-13` | `P2` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_N05` | `F-04` | `P2` | In-Lane Root Cause | `RC602-P2-14` | `P2` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_N05` | `F-05` | `P2` | In-Lane Root Cause | `RC602-P2-15` | `P2` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_N05` | `F-06` | `P3` | In-Lane Root Cause | `RC602-P3-12` | `P3` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_N05` | `F-07` | `P3` | In-Lane Root Cause | `RC602-P3-13` | `P3` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_N05` | `F-08` | `P3` | In-Lane Root Cause | `RC602-P3-14` | `P3` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_N05` | `F-09` | `P3` | In-Lane Root Cause | `RC602-P3-15` | `P3` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_N05` | `F-10` | `P3` | In-Lane Root Cause | `RC602-P3-16` | `P3` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_H05` | `F-01` | `P1` | In-Lane Root Cause | `RC602-P1-08` | `P1` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_H05` | `F-02` | `P2` | Duplicate Merged | `RC602-P2-12` | `P2` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_H05` | `F-03` | `P2` | Duplicate Merged | `RC602-P2-14` | `P2` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_H05` | `F-04` | `P2` | In-Lane Root Cause | `RC602-P2-16` | `P2` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_H05` | `F-05` | `P2` | Duplicate Merged | `RC602-P0-01` | `P0` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_H05` | `F-06` | `P3` | In-Lane Root Cause | `RC602-P3-18` | `P3` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_H05` | `F-07` | `P3` | In-Lane Root Cause | `RC602-P3-19` | `P3` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_H05` | `F-08` | `P3` | In-Lane Root Cause | `RC602-P3-17` | `P3` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_H05` | `F-09` | `P3` | In-Lane Root Cause | `RC602-P3-20` | `P3` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_H05` | `F-10` | `P3` | In-Lane Root Cause | `RC602-P3-21` | `P3` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_X02` | `P0-01` | `P0` | Cross-Crate Handoff | `XHANDOFF-P0-02` | `P0` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P0-02` | `P0` | In-Lane Root Cause | `RC602-P0-01` | `P0` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_X02` | `P0-03` | `P0` | Duplicate Merged (`P0 -> P1`) | `RC602-P1-07` | `P1` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_X02` | `P0-04` | `P0` | Cross-Crate Handoff | `XHANDOFF-P0-03` | `P0` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P0-05` | `P0` | Cross-Crate Handoff | `XHANDOFF-P0-04` | `P0` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P0-06` | `P0` | Cross-Crate Handoff | `XHANDOFF-P0-05` | `P0` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P1-01` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-10` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P1-02` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-11` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P1-03` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-12` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P1-04` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-13` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P1-05` | `P1` | Duplicate Merged | `XHANDOFF-P1-04` | `P1` | `sim-session` | `[PRE-EXISTING]` |
| `R6_X02` | `P1-06` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-14` | `P1` | `sim-session` | `[PRE-EXISTING]` |
| `R6_X02` | `P1-07` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-15` | `P1` | `sim-session` | `[PRE-EXISTING]` |
| `R6_X02` | `P1-08` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-16` | `P1` | `sim-session` | `[PRE-EXISTING]` |
| `R6_X02` | `P1-09` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-17` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P1-10` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-18` | `P1` | `sim-world` | `[PRE-EXISTING]` |
| `R6_X02` | `P2-01` | `P2` | Duplicate Merged | `XHANDOFF-P2-01` | `P2` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P2-02` | `P2` | Cross-Crate Handoff | `XHANDOFF-P2-05` | `P2` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P2-03` | `P2` | Duplicate Merged | `XHANDOFF-P1-08` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P2-04` | `P2` | Cross-Crate Handoff | `XHANDOFF-P2-06` | `P2` | `sim-session` | `[REGRESSION]` |
| `R6_X02` | `P2-05` | `P2` | Duplicate Merged | `RC602-P0-01` | `P0` | `2B` (`sim-combat`) | `[PRE-EXISTING]` |
| `R6_X03` | `X03-05` | `P0` | Duplicate Merged | `XHANDOFF-P0-05` | `P0` | `sim-session` | `[REGRESSION]` |
| `R6_X03` | `X03-09` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-19` | `P1` | `sim-session` | `[PRE-EXISTING]` |
| `R6_X03` | `X03-12` | `P1` | Cross-Crate Handoff | `XHANDOFF-P1-20` | `P1` | `sim-session/sim-world` | `[REGRESSION]` |
| `R6_X03` | `X03-13` | `P1` | Duplicate Merged | `XHANDOFF-P1-12` | `P1` | `sim-session` | `[REGRESSION]` |
| `R6_X03` | `X03-24` | `P3` | Duplicate Merged | `XHANDOFF-P1-08` | `P1` | `sim-session` | `[REGRESSION]` |
