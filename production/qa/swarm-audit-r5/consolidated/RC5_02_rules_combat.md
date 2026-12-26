RAW_INPUT: P0=18 P1=38 P2=43 P3=35
ROOT_CAUSES: P0=5 P1=12 P2=21 P3=18 FALSE_POSITIVES=5 DUPLICATES_MERGED=35
CROSS_CRATE_HANDOFFS: P0=7 P1=15 P2=10 P3=6

# Round 5 Root-Cause Consolidation — Lane `RC5_02` (`sim-rules` & `sim-combat`)

- **Date:** 2026-12-25 (Post-Wave 11)
- **Inputs Interrogated (134 raw findings across 7 reports):**
  - Primary: `R5_N03.md` (`5/9/8/6 = 28`), `R5_H03.md` (`1/3/7/9 = 20`), `R5_N04.md` (`2/4/7/5 = 18`), `R5_H04.md` (`0/4/5/5 = 14`), `R5_N05.md` (`1/2/4/3 = 10`), `R5_H05.md` (`0/1/1/4 = 6`)
  - Cross-cutting: `R5_X02.md` (`9/15/11/3 = 38`)
- **Verification Basis:** Direct line-by-line read-only interrogation of live `v2/crates/{sim-rules,sim-combat,sim-world,sim-session,sim-data}/**`, live `assets/data/*.json`, and v1 oracle `C:/Users/xphuo/IdeaProjects/my-game-oracle/{src/gameplay,native/fight_core}/`. Zero builds/tests/commits executed.
- **Exact Accounting Identity:**
  `RAW_INPUT (134) = IN_LANE_ROOT_CAUSES (56: 43 in 2A sim-rules + 13 in 2B sim-combat) + CROSS_CRATE_HANDOFFS (38: 29 sim-session + 8 sim-world + 1 assets/data) + FALSE_POSITIVES (5) + DUPLICATES_MERGED (35)` -> **`56 + 38 + 5 + 35 = 134` (0 dropped, 0 double-counted)**.

---

## Wave 12 Disjoint Sub-Lane Summary & LOC Budget Guard (`<= 780` LOC)

| Wave 12 Sub-Lane | Crate Ownership | P0 | P1 | P2 | P3 | Total | High-LOC Files Requiring Guard (`<= 780` LOC) |
|---|---|---:|---:|---:|---:|---:|---|
| **`2A`** | `v2/crates/sim-rules/**` | 4 | 9 | 17 | 13 | **43** | `stat_sheet.rs` (742L -> keep `<= 760L` by placing `StatSheetMeta` in new `stat_sheet_meta.rs`), `prose_overlay.rs` (736L -> keep `<= 760L` by placing new tables/participle helpers in `prose_tables.rs` / `prose.rs`), `side_tree.rs` (757L -> ~765L) |
| **`2B`** | `v2/crates/sim-combat/**` | 1 | 3 | 4 | 5 | **13** | `sim_build.rs` (770L -> ~776L; tightest margin: keep edits minimal or extract helper), `ranking.rs` (736L -> deduplicate single-job walk loop in `run_panels_batch` vs `eval_panel_serial`, net ~725L), `build_finalize.rs` (746L -> 747L), `library.rs` (710L -> 716L) |
| **Handoffs** | `sim-session`, `sim-world`, `assets/data` | 7 | 15 | 10 | 6 | **38** | Routed under `## Cross-Crate Handoffs` (do not touch from `2A`/`2B`) |

---

## Verified In-Lane Root Causes — P0 (Compile Blockers, 5)

### `RC502-P0-01` [Sub-Lane `2A`: `sim-rules`] — Undefined `&key` (`E0425`) in `StatSheet::total`
- **File:** `v2/crates/sim-rules/src/character/stat_sheet.rs:429`
- **Raw Sources:** `R5_N03:P0-01` (primary), merged duplicates `R5_H03:P0-1`, `R5_X02:P0-01`
- **True Root Cause:** Wave 11 converted the `self.numeric` branch of `StatSheet::total(&self, stat: &str)` to borrowed `self.num_sums.get(stat)` and removed `let key = stat.to_owned();`, leaving `let Some(list) = self.mods.get(&key) else { return 0.0; };` dangling at line 429 (`E0425`). Blocks compiling `sim-rules` and the entire workspace.
- **Concrete Fix Spec:** Replace `self.mods.get(&key)` with `self.mods.get(stat)` at `stat_sheet.rs:429`. (Delta: `0` LOC; `stat_sheet.rs` stays `742` LOC.)

### `RC502-P0-02` [Sub-Lane `2A`: `sim-rules`] — Missing `character::add_dan_doc` Re-Export (`E0425`) Breaks `rules_core_tests`
- **File:** `v2/crates/sim-rules/src/character/mod.rs:22-25`, `v2/crates/sim-rules/tests/rules_core_tests.rs:412`
- **Raw Sources:** `R5_N03:P0-02`
- **True Root Cause:** `rules_core_tests.rs:412` invokes `character::add_dan_doc(&mut p2, &gd, &sheet_res, 40.0)`, but `character/mod.rs:22-25` does not re-export `add_dan_doc`, `add_tam_ma`, `linh_luc`, or `resisted_tam_ma` from `rules`.
- **Concrete Fix Spec:** Re-export `add_dan_doc, add_tam_ma, linh_luc, resisted_tam_ma` in `v2/crates/sim-rules/src/character/mod.rs:22-25`. (Delta: `+1` LOC -> `36` LOC.)

### `RC502-P0-03` [Sub-Lane `2A`: `sim-rules`] — `rules_crafting_tests.rs:72` Calls Private `refinery::compute_fuel_kiln` (`E0603`)
- **File:** `v2/crates/sim-rules/tests/rules_crafting_tests.rs:72` (visibility at `src/crafting/refinery.rs:14`, `src/crafting/refinery_fuel.rs:277`)
- **Raw Sources:** `R5_N04:P0-01`
- **True Root Cause:** `compute_fuel_kiln` is `pub(super)` in private module `crafting::refinery_fuel` and imported privately in `refinery.rs:14` (`use`, not `pub use`). Integration test `rules_crafting_tests.rs:72` cannot call it (`E0603`).
- **Concrete Fix Spec:** Keep `compute_fuel_kiln` internal; replace line 72 in `rules_crafting_tests.rs` with `let fuel_no_gp = refinery::compute_fuel(&gd, &refinery::RefineRequest { gp_active: false, ..req.clone() }, 1.0);`.

### `RC502-P0-04` [Sub-Lane `2A`: `sim-rules`] — `rules_crafting_tests.rs:145-177` Accesses Nonexistent `CraftPlan::output` (`E0609`)
- **File:** `v2/crates/sim-rules/tests/rules_crafting_tests.rs:145-146, 170-177` (struct at `src/crafting/mod.rs:62`)
- **Raw Sources:** `R5_N04:P0-02`
- **True Root Cause:** `CraftPlan` defines `pub output_item_spec: Option<OutputItemSpec>` (`crafting/mod.rs:62`), not `output`. Lines 145–146 and 170–177 fail with `E0609`.
- **Concrete Fix Spec:** Bind `let alch_out = alch_plan.output_item_spec.as_ref().expect("alch output");` and `let pb_out = pb_plan.output_item_spec.as_ref().expect("pb output");` and update the 5 field assertions to use `alch_out` / `pb_out`.

### `RC502-P0-05` [Sub-Lane `2B`: `sim-combat`] — Unimported `parse_modifier_lines` (`E0425`) in `library_load.rs:169`
- **File:** `v2/crates/sim-combat/src/compiler/library_load.rs:7-10, 169`
- **Raw Sources:** `R5_N05:P0-01`
- **True Root Cause:** Wave 11 replaced `parse_modifier_lines` with `parse_modifier_lines_iter` in the `use super::library::{...}` import at lines 7–10, converting 3 call sites (`it.modifiers`, `ef.lines`, `ef.static_mods`) while leaving the 4th call site for `it.reserve_arts` (`rv.get("grants")`, 32 live entries in `combat_library.json`) calling unqualified `parse_modifier_lines` at line 169 (`E0425`). Blocks compiling `sim-combat` and all downstream crates.
- **Concrete Fix Spec:** Re-add `parse_modifier_lines` to `use super::library::{...}` at `v2/crates/sim-combat/src/compiler/library_load.rs:9`. (Delta: `0` LOC -> `495` LOC.)

---

## Verified In-Lane Root Causes — P1 (High-Severity Formula, Attribution & Parity Bugs, 12)

### `RC502-P1-01` [Sub-Lane `2A`: `sim-rules`] — `character::rules::linh_luc` Double-Applies `comp_strength` (-22% to -39%)
- **File:** `v2/crates/sim-rules/src/character/rules.rs:214-215` (callee `src/cultivation/cong_phap.rs:456, 471`)
- **v1 Oracle:** `src/gameplay/character/character_rules.gd:36-40`
- **Raw Sources:** `R5_N03:P1-01` (primary), merged duplicates `R5_H03:P1-1`, `R5_X02:P0-05` *(severity calibrated from X02's P0 to P1 because workspace scan confirms `rules::linh_luc` currently has 0 production callers; `views/character.rs:432` and `views/fight_compile.rs:415` pass raw `ngo`)*
- **True Root Cause:** `rules::linh_luc` computes `let comp = cong_phap::comp_strength(&cp_cfg, ngo);` (`~0.775..1.275`) and passes `comp` into `cong_phap::tech_power(..., comp)`, which applies `comp_strength(cfg, comp)` a second time (`cong_phap.rs:471`), collapsing `tech_power` by `-22.0%` at `ngo = 45` and `-38.7%` at `ngo = 100`.
- **Concrete Fix Spec:** Delete line 214 and pass raw `ngo` directly: `let tp = crate::cultivation::cong_phap::tech_power(person, &lc, &cp_cfg, ngo);`. Add a unit test in `rules_core_tests.rs` verifying `linh_luc` at `ngo = 100`. (Delta: `-1` LOC -> `310` LOC.)

### `RC502-P1-02` [Sub-Lane `2A`: `sim-rules`] — `StatSheet` Held-Effect Dedup & Way Attribution Double-Apply `Nirvana` (`-60%`) and Flip Dao Do Ownership
- **File:** `v2/crates/sim-rules/src/character/stat_sheet.rs:698-719`, `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:205-232, 561-585`
- **v1 Oracle & Live Data:** `stat_sheet.gd:424-442, 556-590, 664-671`; 5 effects overlap `dao_do_map.json` (with Vietnamese gloss) vs `dao.json` (bare English), notably `"Nirvana (Niết Bàn)"` vs `"Nirvana"` (`hoa`), which carries `lines: [{"key": "healing_taken_pct", "value": -30}]` in `combat_effects.json`.
- **Raw Sources:** `R5_N03:P1-02` *(companion `sim-session` caller wiring routed to `XHANDOFF-P1-01`)*
- **True Root Cause:**
  1. `merge_held_effects` and `merge_way_held_effects` (`stat_sheet.rs:698-715`) check raw string equality (`!self.held_effects.contains(ef)`), storing both `"Nirvana (Niết Bàn)"` and `"Nirvana"`; `apply_effect_static_lines` strips `" ("` on each and applies `healing_taken_pct: -30` twice (`-60%`).
  2. `merge_way_held_effects` (`stat_sheet.rs:711-713`) unconditionally inserts `ef` into `self.way_held_effects` even when Dao Do already owned it, flipping attribution to `"The Way"` / `ModKind::Way` (violating v1 precedence: Dao Do -> Mastery -> Way).
- **Concrete Fix Spec:** Deduplicate `merge_held_effects` and `merge_way_held_effects` by `crate::dao::base_effect_name(ef)`. Only push into `self.way_held_effects` when no effect with the same base name was already in `self.held_effects`, and match by `base_effect_name` inside `is_way_held_effect`. (Delta: `+8` LOC -> `750` LOC.)

### `RC502-P1-03` [Sub-Lane `2A`: `sim-rules`] — Orphaned `second_tech` Cannot Be Cleared After Cap #6 Respec & Stays Active Forever
- **File:** `v2/crates/sim-rules/src/cultivation/cong_phap_progress.rs:297-304`, `v2/crates/sim-rules/src/cultivation/cong_phap.rs:351-363, 571-577`
- **v1 Oracle:** `src/gameplay/cultivation/cong_phap.gd:199-236`, `src/gameplay/dao_do/dao_do_tree.gd:1218`
- **Raw Sources:** `R5_N03:P1-04` *(companion `sim-session` `actions/dao.rs:240-250` cleanup listed in Cross-Crate Companion Actions)*
- **True Root Cause:** `cong_phap_progress::set_slot` (`:297-304`) rejects `TechSlot::Second` whenever `!person_capabilities(person).contains(&cfg.second_main_capability)` even when `key.is_empty()`, soft-locking removal of an orphaned `second_tech` after respeccing out of Cap #6. Meanwhile `cong_phap::slotted` (`:351-363`) and `speed_factor` (`:571-577`) never verify Cap #6, granting permanent free second-main bonuses and `+50%` cultivation speed for 0 Dao Do points.
- **Concrete Fix Spec:**
  1. In `cong_phap_progress.rs:298`, gate the Cap #6 check on `!key.is_empty()` so clearing `TechSlot::Second` with `""` always succeeds.
  2. In `cong_phap.rs:358-362` (`slotted`) and `:571-577` (`speed_factor`), guard `person.second_tech` on `crate::dao::person_capabilities(person).contains(&cfg.second_main_capability)` (for `slotted`, check cap `6` or pass `cfg` via `slotted_with_cfg` while defaulting `slotted` to checking cap `6`). (Delta: `+6` LOC -> `cong_phap.rs` `657`, `cong_phap_progress.rs` `320`.)

### `RC502-P1-04` [Sub-Lane `2A`: `sim-rules`] — `refinery::plan_refine` & `recipe_quote_gd` Award Free `gp_craft_divider_pts` on Kiln Fee Fallback
- **File:** `v2/crates/sim-rules/src/crafting/refinery.rs:286, 311, 345-355, 424-436`
- **v1 Oracle:** `src/gameplay/crafting/refinery.gd:1690-1691, 1970-1971, 2124-2125, 2727-2728, 3063-3064`
- **Raw Sources:** `R5_N04:P1-01` (primary), merged duplicate `R5_X02:P1-10` *(NOTE: the `alchemy.rs` sub-claim of `R5_X02:P1-10` is REJECTED against v1 `alchemy.gd:75-78, 391-395` & `great_projects_perks.gd:1077-1085` — see False Positives section; do NOT change `alchemy.rs`!)*
- **True Root Cause:** In v1 `refinery.gd`, all 5 refining paths pass `sc_opts["ignore_great_project"] = true` whenever `not use_gp_kiln`. In v2, `plan_refine` (`:311`) and `recipe_quote_gd` (`:424`) evaluate `success_chance(gd, req)` *before* `quote_gp_kiln_strict` and gate `gp_div` on `req.gp_active` instead of `q.use_gp_kiln`, granting free divider odds whenever purse falls back to non-kiln fuel.
- **Concrete Fix Spec:** Extract `fn success_chance_inner(gd: &GameData, req: &RefineRequest, use_gp_kiln: bool) -> Breakdown` (public `success_chance` forwards `req.gp_active`). In `plan_refine` and `recipe_quote_gd`, compute `q = quote_gp_kiln_strict(...)` first and build `chance_bd = success_chance_inner(gd, req, q.use_gp_kiln)`. (Delta: `+8` LOC -> `445` LOC.)

### `RC502-P1-05` [Sub-Lane `2A`: `sim-rules`] — `bilingual::soften_senior_dao_lu` Leaks Vietnamese `"ta"` / `"đạo hữu"` into `zh_CN` Dialogue
- **File:** `v2/crates/sim-rules/src/text/bilingual.rs:354-376`
- **Live Data:** `assets/data/l10n/zh_CN/npc_dialogue_lines.json` (`address_mode: "relational"`, `address_table.senior.self = "我"`, `address_table.peer.you = "道友"`)
- **Raw Sources:** `R5_N04:P1-02` (primary), merged duplicate `R5_H04:P1-01`
- **True Root Cause:** Because `zh_CN` uses `address_mode: "relational"` (`vocative_mode == false`), `bilingual.rs:372` unconditionally sets `forms.me = "ta".to_owned()` (and falls back `p_you` to `"đạo hữu"`, `p_voc` to `"Đạo hữu"`), corrupting live `zh_CN` senior `dao_lu` accept/refuse replies with Vietnamese `"ta"`.
- **Concrete Fix Spec:** In relational mode, resolve `forms.me` from `table.address_table.get("senior").and_then(|e| e.get("self")).filter(|s| !s.is_empty())` with `Lang`-keyed default (`Lang::Zh => "我"`, `Lang::En => "I"`, `Lang::Vi => "ta"`), and key `p_you` / `p_voc` defaults on `lang` (`Lang::Zh => "道友"`, `Lang::Vi => "đạo hữu"`, `Lang::En => "Đạo hữu"`). (Delta: `+10` LOC -> `679` LOC.)

### `RC502-P1-06` [Sub-Lane `2A`: `sim-rules`] — Inverted `!` on `guarded_coda` / `guarded_coda_lead` Combat-Duel Exclusion in `prose.rs`
- **File:** `v2/crates/sim-rules/src/text/prose.rs:301-310`
- **v1 Oracle:** `src/gameplay/world/prose_composer.gd:1341-1347, 1543-1549`
- **Raw Sources:** `R5_N04:P1-03`
- **True Root Cause:** Lines 302 and 307 negate `COMBAT_DUEL_COMP_IDS.contains(&ctx.comp_id.as_str())` with `!`, excluding solitude/politics codas (`NON_DUEL_GUARDED_CODA_INDICES`) on peaceful events and permitting them on combat duels — the exact opposite of v1.
- **Concrete Fix Spec:** Remove `!` on `prose.rs:302` and `prose.rs:307`. (Delta: `0` LOC -> `527` LOC.)

### `RC502-P1-07` [Sub-Lane `2A`: `sim-rules`] — `great_power_shift` Rank Drops Routed to `"somber"` Death Codas Instead of `"sect"` Negative Codas
- **File:** `v2/crates/sim-rules/src/text/prose.rs:393-394`, `v2/crates/sim-rules/src/text/prose_overlay.rs:518-527, 686-692`
- **v1 Oracle:** `src/gameplay/world/prose_composer.gd:1367-1370, 1410, 2378`
- **Raw Sources:** `R5_N04:P1-04`
- **True Root Cause:** `prose.rs:394` sets `non_personal_ruin_or_fall` for ALL `DECLINE_GP_SHIFT_KINDS` (`top6_exit`, `exited_top6`, `sect_demoted`, `sect_schism`), causing `mood_of` (`prose_overlay.rs:520`) to force `"somber"` death/bereavement codas onto non-destructive rank demotions and breaking the `use_strict` `codas.sect` decline branch at `prose_overlay.rs:686-692`.
- **Concrete Fix Spec:** Restrict `prose.rs:394` to `|| (comp_id == "great_power_shift" && matches!(kind, "sect_shattered" | "sect_fall" | "sect_dissolution"))`. (Delta: `+1` LOC -> `528` LOC.)

### `RC502-P1-08` [Sub-Lane `2A`: `sim-rules`] — `prose_overlay::mood_of` & `prose::render_event` Misclassify Setbacks, Omit `"annihilation"` / `_SOMBER_MEM_KINDS`, and Miss `tie_end` Mourning
- **File:** `v2/crates/sim-rules/src/text/prose_overlay.rs:492-535`, `v2/crates/sim-rules/src/text/prose.rs:392`
- **v1 Oracle:** `src/gameplay/world/prose_composer.gd:101-125, 2352-2390, 3251-3259`
- **Raw Sources:** `R5_H04:P1-03` (primary), merged duplicate `R5_N04:P2-02`
- **True Root Cause:**
  1. `prose_overlay.rs:508` checks `is_non_bereavement_kind(&ctx.kind)` even when `ctx.outcome` is non-empty, preempting `"setback"` on `seclusion_trial`+`scarred`, `alchemy_grand_concoction`+`cauldron_ruined`, and `pilgrimage_holy_peak`+`pilgrimage_repelled` (v1 `prose_composer.gd:2358-2361` checks `kd` only when `oc.is_empty()`).
  2. `prose_overlay.rs:504-526` omits `"annihilation"` from somber outcomes (`_SOMBER_OUTCOMES`) and omits `memory_entry` kinds `"death"`, `"death_duel"`, `"sect_fall"`, `"sect_shattered"` (`_SOMBER_MEM_KINDS`).
  3. `prose.rs:392` omits `comp_id == "tie_end"` from `is_mourning` (`prose_composer.gd:3252`), leaving `tie_end` exposed to blood/pill-mortality somber codas and missing `inflections_memory.bereavement`.
- **Concrete Fix Spec:** Add `comp_id == "tie_end" ||` at `prose.rs:392`. In `prose_overlay.rs:504-527`, add `"annihilation"` to somber outcomes, gate `is_non_bereavement_kind(&ctx.kind)` on `ctx.outcome.is_empty()` (matching v1 `is_survival_or_victory`), and add `(comp_id == "memory_entry" && matches!(ctx.kind.as_str(), "death" | "death_duel" | "sect_fall" | "sect_shattered"))` to `"somber"`. (Delta: `+10` LOC -> `prose_overlay.rs` `746` LOC `<= 780`.)

### `RC502-P1-09` [Sub-Lane `2A`: `sim-rules`] — Missing v1 Martial Coda Context Exclusions (`[2, 3, 14, 20, 21, 32, 34]`)
- **File:** `v2/crates/sim-rules/src/text/prose.rs:291-300`, `v2/crates/sim-rules/src/text/prose_tables.rs`, `v2/crates/sim-rules/src/text/prose_overlay.rs:632-699`
- **v1 Oracle:** `src/gameplay/world/prose_composer.gd:1430-1455`
- **Raw Sources:** `R5_H04:P1-04`
- **True Root Cause:** v2 never filters martial codas `2` (scorched earth) and `3` (healing-pill prices) off non-battle/non-lethal events, nor `[14, 20, 21, 32, 34]` (broken stone / border patrol / ward-stone) off `artifact_chronicle` / `coloc_betrayal` / `betrayal`.
- **Concrete Fix Spec:** Define `SCORCHED_EARTH_MARTIAL_CODA_IDX = 2`, `HEALING_PILL_MARTIAL_CODA_IDX = 3`, and `COMBAT_AFTERMATH_MARTIAL_CODA_INDICES = &[14, 20, 21, 32, 34]` in `prose_tables.rs` (`236` LOC), and apply the exact v1 `allow_scorched` / `allow_pill_price` / `allow_combat_aftermath` exclusions in `prose.rs::allowed_indices` (`"martial_coda"` arm, keeping `prose_overlay.rs` within LOC budget). (Delta: `+18` LOC in `prose.rs` -> `546` LOC, `+4` in `prose_tables.rs` -> `240` LOC.)

### `RC502-P1-10` [Sub-Lane `2B`: `sim-combat`] — Out-of-Range `to_realm_index = 5` on Ascension Step in `tribulation_rules::parse_step`
- **File:** `v2/crates/sim-combat/src/tribulation_rules.rs:439-440, 475`
- **v1 Oracle:** `src/gameplay/tribulation/tribulation_runner.gd:48-51, 977-979`
- **Raw Sources:** `R5_N05:P1-01`
- **True Root Cause:** `hoa_than_to_ascension` in `assets/data/tribulation_rules.json` sets `"from_realm": "hoa_than"` (`4`), `"to_realm": "ascension"` (not a realm slug), and `"is_ascension": true`. `parse_step` falls back to `(from_realm_index + 1).max(0) == 5` (out of range for 5 realms `0..=4`), causing callers like `sim-session/src/god_mode/ops_npc.rs:642-646` to corrupt `p.realm_index` to `5`.
- **Concrete Fix Spec:** Parse `is_ascension` (`raw.get("is_ascension").and_then(DataVal::as_bool).unwrap_or(false) || step_id == "hoa_than_to_ascension"`), compute `max_realm = gd.realms.len().saturating_sub(1) as i64`, and fallback `to_realm_index` to `if is_ascension { from_realm_index.clamp(0, max_realm) } else { (from_realm_index + 1).clamp(0, max_realm) }`. (Delta: `+9` LOC -> `518` LOC.)

### `RC502-P1-11` [Sub-Lane `2B`: `sim-combat`] — Explicit `"pill": {"count": 0}` Fails to Disable Auto-Preload of 2 Combat Pills
- **File:** `v2/crates/sim-combat/src/compiler/pack_profile.rs:434-458`, `v2/crates/sim-combat/src/compiler/sim_build.rs:375-399`
- **v1 Oracle:** `native/fight_core/src/pack_common.hpp:775, 3813-3838`, `build_compiler.hpp:6091-6110` (already handled in `build_stages.rs:529-530`)
- **Raw Sources:** `R5_N05:P1-02`
- **True Root Cause:** `Profile::default()` sets `pill_count: -1`, which triggers auto-preload of 2 pills in `index_effects` (`types/profile.rs:470`) for `BurnPill`/`PillDouble` fighters unless `pill_count == 0`. Both `unpack_misc_profile` (`pack_profile.rs:439`) and `compile_misc_fields` (`sim_build.rs:380`) skip resetting `p.has_pill = false; p.pill_count = 0;` when `pcount <= 0`, silently granting 2 free pills despite explicit `"pill": {"count": 0}`.
- **Concrete Fix Spec:** Add `else { p.has_pill = false; p.pill_count = 0; }` to the `if pcount > 0` blocks in `pack_profile.rs:440` and `sim_build.rs:381`. (Delta: `+3` LOC in `pack_profile.rs` -> `600`; `+3` LOC in `sim_build.rs` -> `773` `<= 780`.)

### `RC502-P1-12` [Sub-Lane `2B`: `sim-combat`] — `run_tribulation` Sanctuary Post-Scaling Fabricates `raw = 1.0`, Breaking `sanctuary_m_eff_floor`
- **File:** `v2/crates/sim-combat/src/tribulation.rs:149-155, 400-419`
- **v1 Oracle:** `src/gameplay/tribulation/tribulation_runner.gd:179-202`
- **Raw Sources:** `R5_H05:P1-1` (primary), merged duplicate `R5_N05:P2-01` *(companion `sim-session` inverted `sanctuary_prep_mult` caller bug routed to `XHANDOFF-P0-04`)*
- **True Root Cause:** When `!params.sanctuary_already_applied && params.sanctuary_prep_mult > 1.0 + 1e-9` and `params.wave_raw_m_eff` is empty/short, `tribulation.rs:402-415` falls back to `raw = 1.0`, then multiplies boss `n_body`/`n_qi` by `apply_sanctuary_m_eff(1.0, mult, floor) / 1.0`. Because real bosses have `raw_m_eff` in `1.05..3.0+` (or `< 1.0` in tests), this either drops bosses below `sanctuary_m_eff_floor` (`0.40 < 0.50`) or leaves them up to `2x` too strong (`1.25` vs `0.625`).
- **Concrete Fix Spec:** Add `pub raw_m_eff: Option<f64>` to `TribulationBossWave` (default `None` on construction helpers, populated alongside `compile_tribulation_boss`); resolve `let raw = bw.raw_m_eff.or_else(|| params.wave_raw_m_eff.get(idx).copied()).filter(|&m| m > 1e-9);` and apply `apply_sanctuary_m_eff(raw, mult, floor) / raw` only when `Some(raw)` (if `None`, apply `1.0 / params.sanctuary_prep_mult` clamped conservatively or require callers to pre-apply via `effective_pool_mult_with_sanctuary` + `sanctuary_already_applied: true` and document the invariant). (Delta: `+10` LOC -> `587` LOC.)

---

## Verified In-Lane Root Causes — P2 (Medium-Severity Parity, Safety, Validation, RSS & Test Bugs, 21)

### `RC502-P2-01` [Sub-Lane `2A`: `sim-rules`] — Vacuous Kiln-Fallback & Named-Item Tests + Weak Assertions in `sim-rules/tests/`
- **File:** `v2/crates/sim-rules/tests/rules_crafting_tests.rs:58-82, 344, 564-585`, `v2/crates/sim-rules/tests/rules_core_tests.rs:365-367, 544-577`
- **Raw Sources:** `R5_N04:P2-07` (primary), merged duplicates `R5_H04:P1-02`, `R5_H04:P2-05`, `R5_N04:P3-05`
- **True Root Cause:**
  1. `rules_crafting_tests.rs:76-81` evaluates `if 945 < 806` (`false`), silently skipping the `RC02-P1-10` refinery kiln fallback assertion.
  2. `rules_crafting_tests.rs:565` searches `gd.named_items` for `d.base.contains("sword")` — 0 of 754 entries in `assets/data/items_named.json` contain `"sword"` (all 32 base slugs are Vietnamese: `phi_kiem`, `dao_bao`, etc.), silently skipping the `RC02-P1-06` regression check.
  3. Weak assertions: `formations::upkeep` asserts `>=` instead of `>` (`:582`), `zh_res.text` only checks `!contains('道')` (`:344`), `atk` allows `11.4..=27.0` (`rules_core_tests.rs:366`), and `controlled_linear` lacks direct coverage (`:544-565`).
- **Concrete Fix Spec:** Set `gp_fee: 300` so `fuel_no_gp < fuel_gp + gp_fee` unconditionally, remove the `if` guard, and assert `fb_plan.breakdown.total` excludes `gp_craft_divider_pts`; match `d.base == "phi_kiem" || d.base == "dao_bao"` with `.expect(...)`; tighten `>=` to `>`, exact-assert `zh_res.text`, `soften_senior_dao_lu` on `zh_CN`, `atk` range, and add a `controlled_linear` unit test.

### `RC502-P2-02` [Sub-Lane `2A`: `sim-rules`] — `SheetContext::abode_eff_level` Is an Unread, Mis-Modeled Stub; `apply_phase3_formations` Omits Dormancy Check
- **File:** `v2/crates/sim-rules/src/character/stat_sheet.rs:165`, `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:235-287`
- **v1 Oracle:** `src/gameplay/crafting/formations.gd:268-272`, `src/gameplay/world/cave_abode.gd:138-140`
- **Raw Sources:** `R5_N03:P2-01` (primary — *fix spec corrected against v1 oracle*), merged duplicate `R5_H03:P3-4` *(its `_mastery_idx` half is tracked in `RC502-P3-03`)*
- **True Root Cause:** `SheetContext::abode_eff_level: Option<f64>` (`stat_sheet.rs:165`) is never read anywhere in `stat_sheet_phases.rs`. Crucially, v1 `formations.gd:268` calls `CaveAbode.eff_level(gd, home_qi, c.id, "f:%s" % f.id, lv, 0)`, which (`cave_abode.gd:138-140`) returns **`0` iff `"f:<id>"` is in the abode's `dormant` array, else `level`** — NOT a numeric level cap!
- **Concrete Fix Spec:** Replace unused `pub abode_eff_level: Option<f64>` in `SheetContext` with `pub dormant_formations: &'a [String]` (default `&[]`) and skip any formation in `apply_phase3_formations` whose `fdef.id` or `format!("f:{}", fdef.id)` appears in `ctx.dormant_formations`. (Companion caller wiring in Cross-Crate Companion Actions.) (Delta: `+4` LOC -> `stat_sheet_phases.rs` `687`, `stat_sheet.rs` `742`.)

### `RC502-P2-03` [Sub-Lane `2A`: `sim-rules`] — `StatSheet::total_except_kinds` Ignores Non-Item Kinds in Numeric Mode & `combat_mode` Scoped Retains Canceled `0.0` Unsorted
- **File:** `v2/crates/sim-rules/src/character/stat_sheet.rs:311-323, 495-506`
- **v1 Oracle:** `src/gameplay/character/stat_sheet.gd:1272-1290`
- **Raw Sources:** `R5_N03:P2-05` (primary), merged duplicate `R5_X02:P2-10`
- **True Root Cause:**
  1. In `self.numeric` mode, `total_except_kinds` subtracts only `ModKind::Item` and `ModKind::ItemSideTree`; passing any other kind silently returns the unexcluded sum, diverging from full mode.
  2. In `add_mod` (`:311-321`), when `combat_mode || numeric` merges a scoped modifier whose quantized sum cancels (`pq + q == 0`), a `0.0` entry remains in `self.scoped` (v1 `stat_sheet.gd:1279` drops `q == 0`), and `self.scoped` is unsorted in `combat_mode` (v1 sorts by `scope_key` at `:1276`).
- **Concrete Fix Spec:** Remove the canceled `self.scoped` entry when `pq + q == 0` and keep `self.scoped` sorted by `(stat, scope)` in `combat_mode`; add `debug_assert!(excluded.iter().all(|k| matches!(k, ModKind::Item | ModKind::ItemSideTree)))` and document the numeric-mode contract on `total_except_kinds`. (Delta: `+6` LOC.)

### `RC502-P2-04` [Sub-Lane `2A`: `sim-rules`] — RSS / Hot-Path: `StatSheet::new` Clones ~150+ Stat Strings and `bonus_curves`/`bonus_ceilings` on Every Build
- **File:** `v2/crates/sim-rules/src/character/stat_sheet.rs:219-256`
- **v1 Oracle:** `src/gameplay/character/stat_sheet.gd:74-230` (cached immutable `_gd_meta_for(gd)`)
- **Raw Sources:** `R5_X02:P2-04`
- **True Root Cause:** Every `StatSheet::new` builds a fresh `OrdMap<String, f64>` of ~150+ cloned `units` keys and deep-clones `bonus_curves` and `bonus_ceilings` — executed twice per character (`pre_sheet` + final `sheet`) on every tick and action.
- **Concrete Fix Spec:** Extract a read-only `Arc<StatSheetMeta>` struct (in a new sibling module `v2/crates/sim-rules/src/character/stat_sheet_meta.rs` so `stat_sheet.rs` drops ~15 LOC and stays `<= 755` LOC!) with `StatSheetMeta::from_game_data(gd)` + deterministic single-slot fingerprint cache + `clear_stat_sheet_meta_cache()`, and store `meta: Arc<StatSheetMeta>` on `StatSheet`.

### `RC502-P2-05` [Sub-Lane `2A`: `sim-rules`] — `way_glimpse.rs` Drops `req.tech_kinds` in Offers and Lacks Empty-`GameData` Fallbacks
- **File:** `v2/crates/sim-rules/src/dao/way_glimpse.rs:168-193, 254-270`
- **v1 Oracle:** `src/gameplay/dao/dao_way.gd:1270-1295, 1578, 1620-1660`
- **Raw Sources:** `R5_N03:P2-06` (primary), merged duplicate `R5_H03:P3-2`
- **True Root Cause:** `glimpse_offers_with_manuals` (`:257`) calls `meets_requirement` instead of `meets_requirement_with_techs` (dropping `req.tech_kinds`), and `glimpse_slot_key` / `glimpse_offers_with_manuals` omit `gd.dao_constants.raw.is_empty()` defaults (`realm_min = 1`, `per_realm = 1`, `offer_size = 3`).
- **Concrete Fix Spec:** Add `pub tech_kinds: Vec<String>` to `ManualAffinity`, call `meets_requirement_with_techs(w, &state.root, &manuals.tech_kinds, gd)` at line 257, and apply v1 defaults `(1, 1, 3)` when `gd.dao_constants.raw.is_empty()`. (Delta: `+10` LOC -> `497` LOC.)

### `RC502-P2-06` [Sub-Lane `2A`: `sim-rules`] — `cong_phap::technique_entry` & `add_mastery` Ignore `val.level` Fallback and Unhydrated `entry.def == None`
- **File:** `v2/crates/sim-rules/src/cultivation/cong_phap.rs:251-277`, `v2/crates/sim-rules/src/cultivation/cong_phap_progress.rs:131, 152`
- **Raw Sources:** `R5_N03:P2-08`
- **True Root Cause:** Unlike `sim-session` view builders (`entry.layer.unwrap_or(entry.level.unwrap_or(1))` + `gd.items_cong_phap.templates` fallback), `technique_entry` reads only `val.layer.unwrap_or(1)` and returns empty `bonuses`/`names` when `val.def` is `None`; `add_mastery` returns `0` when `entry.def` is `None`.
- **Concrete Fix Spec:** Use `val.layer.or(val.level).unwrap_or(1).max(1)` in `technique_entry` and `add_mastery`, and add `technique_entry_with_gd(person, key, gd)` falling back to `gd.items_cong_phap.templates`. (Delta: `+15` LOC -> `cong_phap.rs` `672`, `cong_phap_progress.rs` `321`.)

### `RC502-P2-07` [Sub-Lane `2A`: `sim-rules`] — `attempt.rs` `protector_tam_ma_saved` Is Not Clamped Against `tam_ma_max`
- **File:** `v2/crates/sim-rules/src/cultivation/attempt.rs:398-403`
- **v1 Oracle:** `src/gameplay/cultivation/cultivation_rules.gd:684-689`
- **Raw Sources:** `R5_H03:P2-5`
- **True Root Cause:** Computing `(resisted(raw_gain) - out.tam_ma_gained).max(0.0)` over-reports `protector_tam_ma_saved` when `person.tam_ma` is near `tam_ma_max`, whereas v1 simulates unmitigated `add_tam_ma` capped at `tam_ma_max`.
- **Concrete Fix Spec:** Snapshot `let tm_before = person.tam_ma;` before `add_tam_ma`, compute `let unmit_gained = (tm_before + resisted(raw_gain)).clamp(0.0, tam_ma_max) - tm_before;`, and set `out.protector_tam_ma_saved = (unmit_gained - out.tam_ma_gained).max(0.0);`. (Delta: `+6` LOC -> `423` LOC.)

### `RC502-P2-08` [Sub-Lane `2A`: `sim-rules`] — `traits::add_mods` Clamps Out-of-Range Talent Tier Index to Last Tier Name
- **File:** `v2/crates/sim-rules/src/character/traits.rs:379-384`
- **v1 Oracle:** `src/gameplay/character/npc_traits.gd:2190-2192`
- **Raw Sources:** `R5_H03:P2-7`
- **True Root Cause:** `names.get(ti.min(names.len().saturating_sub(1)))` clamps out-of-range tier indices to the top tier's name instead of falling back to the trait family name as in v1 (`names_vi[idx] if idx < names_vi.size() else fam.name_vi`).
- **Concrete Fix Spec:** Replace `names.get(ti.min(names.len().saturating_sub(1)))` with `names.get(ti)` at `traits.rs:381`. (Delta: `0` LOC -> `469` LOC.)

### `RC502-P2-09` [Sub-Lane `2A`: `sim-rules`] — `prose::allowed_indices` Strips Drawn-War Codas on All Martial Events with Empty `outcome`
- **File:** `v2/crates/sim-rules/src/text/prose.rs:95-110, 291-300`
- **v1 Oracle:** `src/gameplay/world/prose_composer.gd:1326, 1348, 2341-2350`
- **Raw Sources:** `R5_N04:P2-01`
- **True Root Cause:** `DRAWN_WAR_OUTCOMES` includes `""`, and `prose.rs:291-300` checks `DRAWN_WAR_OUTCOMES.contains(&ctx.outcome.as_str())` without gating on `ctx.comp_id == "war_ended"`, stripping 8 valid martial codas from `war_declared`, `sect_war`, `sect_war_battle`, and martial `memory_entry` events whose `outcome` is empty.
- **Concrete Fix Spec:** Gate both `"martial_coda"` and `"martial_coda_lead"` drawn-war exclusions on `ctx.comp_id == "war_ended" && DRAWN_WAR_OUTCOMES.contains(&ctx.outcome.as_str())`. (Delta: `0` LOC.)

### `RC502-P2-10` [Sub-Lane `2A`: `sim-rules`] — `prose::render_event` `is_alchemy` & `prose_tables::kind_theme` Ignore `outcome` (`cauldron_ruined`, `alchemy_setback`)
- **File:** `v2/crates/sim-rules/src/text/prose.rs:395-397`, `v2/crates/sim-rules/src/text/prose_tables.rs:190-232`
- **v1 Oracle:** `src/gameplay/world/prose_composer.gd:1232-1235`
- **Raw Sources:** `R5_H04:P2-03`
- **True Root Cause:** `is_alchemy` checks only `kind`/`mem_kind` for `"alchemy"`/`"concoction"`, missing `"cauldron_ruined"` and `"alchemy_setback"` (including in `outcome`), and `kind_theme` omits them from `"craft"`.
- **Concrete Fix Spec:** Match `prose_composer.gd:1232-1235` in `prose.rs:395-397` (check `kind`, `outcome`, `mem_kind` against the v1 alchemy set) and add `"cauldron_ruined" | "alchemy_setback"` to `"craft"` in `prose_tables.rs::kind_theme`. (Delta: `+4` LOC.)

### `RC502-P2-11` [Sub-Lane `2A`: `sim-rules`] — Hardcoded English Fallback `defaults` in `prose_overlay::assemble` & `locale == "en"` Prefix Check
- **File:** `v2/crates/sim-rules/src/text/prose_overlay.rs:228-257`, `v2/crates/sim-rules/src/text/prose.rs:363-365`
- **Raw Sources:** `R5_H04:P2-04`
- **True Root Cause:** If any `defaults` key is missing/empty in a VI/ZH `prose_composer` overlay, `prose_overlay.rs:231-241` injects English literals (`"a wandering cultivator"`, etc.), and `prose.rs:363` checks `locale == "en"` instead of `locale.starts_with("en")` (e.g. `"en_US"`).
- **Concrete Fix Spec:** Place locale-keyed fallback defaults (`Vi`/`En`/`ZhCn`) in `prose_tables.rs` (keeping `prose_overlay.rs <= 760` LOC), look them up by `ov.resolved` in `assemble`, and use `locale.starts_with("en")` at `prose.rs:363`. (Delta: `+4` in `prose_overlay.rs`, `+20` in `prose_tables.rs` -> `260` LOC.)

### `RC502-P2-12` [Sub-Lane `2A`: `sim-rules`] — `slots::controlled_linear` Clamps `sense_step` to `1e-6`, Exploding Slots When `artifact_slot_sense_step <= 0.0`
- **File:** `v2/crates/sim-rules/src/items/slots.rs:103-105, 424-437`
- **v1 Oracle:** `src/gameplay/items/equip_slots.gd:206, 294`
- **Raw Sources:** `R5_N04:P2-03`
- **True Root Cause:** `sense_step = (cfg.artifact_slot_sense_step * ds_ref).max(1e-6)` turns a `0.0` step (or `0.0` `than_thuc_mult`) into `eff_than_thuc / 1e-6` (millions of slots) instead of `0` slots (`if step > 0.0` in v1).
- **Concrete Fix Spec:** Remove `.max(1e-6)` on `ds_ref` and `sense_step`, and guard `let sense_slots = if tt_mult <= 0.0 || sense_step <= 0.0 { 0 } else { gmath::floori(eff_than_thuc / sense_step + 1e-9).max(0) };`. (Delta: `0` LOC -> `530` LOC.)

### `RC502-P2-13` [Sub-Lane `2A`: `sim-rules`] — `refinery::plan_refine` Omits Tier/Grade Upper-Bounds Refusals
- **File:** `v2/crates/sim-rules/src/crafting/refinery.rs:310-388`
- **v1 Oracle:** `src/gameplay/crafting/refinery.gd:1510-1512` (`check_tier_raise`, `check_temper_b`)
- **Raw Sources:** `R5_N04:P2-04` (primary), merged duplicate `R5_H04:P3-02`
- **True Root Cause:** `plan_refine` never refuses `req.tier > max_tier` (`4`), `req.from_tier >= max_tier` on `OP_TIER_RAISE`/`OP_COMMISSION`, or `req.grade >= max_grade` (`4`) on `OP_TEMPER_B` — approving out-of-range plans with `OutputItemSpec.tier = req.tier` (`99`) or `fuel = 1`.
- **Concrete Fix Spec:** Validate `req.tier <= max_tier` (`"invalid_tier"`), `req.from_tier < max_tier` for `OP_TIER_RAISE`/`OP_COMMISSION` (`"max_tier"`), and `req.grade < max_grade` for `OP_TEMPER_B` (`"max_grade"`) at the top of `plan_refine`. (Delta: `+20` LOC -> `465` LOC.)

### `RC502-P2-14` [Sub-Lane `2A`: `sim-rules`] — `bilingual.rs` Ignores Overlay `tone_by_trait` Fallback and Fails to Suppress `spouse_mode` for Own `dao_lu`
- **File:** `v2/crates/sim-rules/src/text/bilingual.rs:210, 454-462`
- **v1 Oracle:** `src/gameplay/interaction/dialogue_voice.gd:127-130, 972-973`
- **Raw Sources:** `R5_N04:P2-05`
- **True Root Cause:**
  1. Line 210 resolves tone solely from `dl_vi.tone_by_trait`, making `bilingual_overlay.rs:64` `inherit_missing_tones` dead when `dl_vi` is empty.
  2. Lines 454–462 set `spouse_mode = "married"` whenever `!extras.spouse_name.is_empty()`, even when `req.bond_ties` contains `"dao_lu"` (the speaker IS the player's own spouse, which v1 `dialogue_voice.gd:972-973` forces to `mode = ""`).
- **Concrete Fix Spec:** Resolve tone from the first non-empty `tone_by_trait` across `[Some(dl_vi), dl_en, dl_zh]`; in `pick_template`, set `let is_player_spouse = req.bond_ties.iter().any(|t| t == "dao_lu");` and force `spouse_mode = ""` when `is_player_spouse`. (Delta: `+6` LOC -> `685` LOC.)

### `RC502-P2-15` [Sub-Lane `2A`: `sim-rules`] — `Tier2Renderer::merged_dialogue_doc` / `merge_dialogue_overlay_doc` Still Splice EN Prose into `zh_CN`
- **File:** `v2/crates/sim-rules/src/text/tier2.rs:161-190, 347-446`
- **Raw Sources:** `R5_H04:P2-01`
- **True Root Cause:** While `bilingual_overlay.rs` is locale-pure, `merged_dialogue_doc` and re-exported `merge_dialogue_overlay_doc` still merge fallback EN `person_lines`, `lines`, `world_flag_lines`, `bond_lines`, and `regional_rumours` into a `zh_CN` document whose `address_table` remains Chinese (latent Sino-English corruption trap; 0 prod callers today).
- **Concrete Fix Spec:** Restrict `merge_dialogue_overlay_doc` (or `merged_dialogue_doc`) so EN prose buckets are never spliced into a non-empty `zh_CN` relational overlay (inherit structural `tone_by_trait` / `fallback_empty` only, matching `bilingual_overlay.rs`, and update `rules_crafting_tests.rs:386, 533` accordingly). (Delta: `-10` LOC -> `594` LOC.)

### `RC502-P2-16` [Sub-Lane `2A`: `sim-rules`] — `bilingual_address::row_defaults` Hardcodes Vietnamese Pronouns for All Relational Locales
- **File:** `v2/crates/sim-rules/src/text/bilingual_address.rs:94-120`
- **Raw Sources:** `R5_H04:P2-02`
- **True Root Cause:** Live `zh_CN/npc_dialogue_lines.json` currently defines all 12 `address_table` rows, but any missing row in a partial/modded `zh_CN` relational overlay falls back to Vietnamese `"ngươi"`/`"ta"`/`"nương tử"`/`"đạo hữu"` via `row_defaults`.
- **Concrete Fix Spec:** Add a `row_defaults_for_lang(row, listener_female, lang)` (or inspect `address_mode` / `Lang`) supplying Chinese defaults (`"你"`/`"我"`, `"道友"`/`"在下"`, `"道侣"`/`"我"`, `"徒儿"`/`"为师"`, `"师父"`/`"徒儿"`, etc.) for `Lang::Zh`. (Delta: `+18` LOC -> `267` LOC.)

### `RC502-P2-17` [Sub-Lane `2A`: `sim-rules`] — `beasts::advance_tu_vi` Skips Tag-Based Family Inference for `mount_unlocked`
- **File:** `v2/crates/sim-rules/src/character/beasts.rs:296-303`
- **v1 Oracle:** `src/gameplay/character/beast_keeper.gd:130`, `src/gameplay/character/companion_rules.gd:204-224`
- **Raw Sources:** `R5_N04:P2-06`
- **True Root Cause:** `advance_tu_vi` requires `!beast.family_id.is_empty()` instead of falling back to `infer_family(cfg, &beast.tags)` over `creatures_linh_thu.json["family_inference_order"]` / `match_tags`, so hatched juveniles lacking pre-populated `family_id` never unlock `"mount"` on maturation.
- **Concrete Fix Spec:** Add `pub fn infer_family(gd: &GameData, tags: &[String]) -> Option<String>` matching `companion_rules.gd:204-215` and use it in `advance_tu_vi` when `beast.family_id.is_empty()`. (Delta: `+18` LOC -> `452` LOC.)

### `RC502-P2-18` [Sub-Lane `2B`: `sim-combat`] — Unclamped `start_k` / Unchecked Ladder Indexing, `step *= 2` Overflow & `bracket_stop <= 0` Infinite Loop in `ranking.rs`
- **File:** `v2/crates/sim-combat/src/ranking.rs:179-181, 321, 360-381, 442-445, 456-460, 601, 682, 699`
- **Raw Sources:** `R5_N05:P2-02` (primary), merged duplicate `R5_H05:P2-1`
- **True Root Cause:**
  1. `PanelWalkState::new` stores `start_k` unclamped, and `rung_profile`, `solve_base`, `eval_panel_serial`, and `run_panels_batch` perform unchecked `[(k - k_min) as usize]` and `[realm]` slice indexing (panics on out-of-range `start_k`, `p.k`, or `realm`).
  2. `self.step *= 2` and `self.cur_k + delta` in `advance` can overflow `i32`.
  3. `bracket_stop <= 0` (e.g. `knobs.coarse_bracket <= 0`) loops forever in `WalkPhase::Bisect` when `last_loss == last_win + 1`; `step <= 0` stalls on probe 1.
- **Concrete Fix Spec:** Clamp `cur_k: start_k.clamp(k_min, k_max.max(k_min))`, `step: step.max(1)`, and `bracket_stop: bracket_stop.max(1)` in `PanelWalkState::new`; use `saturating_mul(2)` / `saturating_add` in `advance`; clamp `(k - k_min)` in `rung_profile`/`solve_base` and guard `job.realm < ladder.realm_count()` in `eval_panel_serial`/`run_panels_batch`. Also deduplicate the single-job loop in `run_panels_batch` (`:640-711`) against `eval_panel_serial` (`:550-611`) so `ranking.rs` drops from `736` to `~715` LOC (`<= 780`).

### `RC502-P2-19` [Sub-Lane `2B`: `sim-combat`] — Silent Validation Drops in `parse_lib_ward` and Missing `|cost_red| > 1.0` Guard in `parse_modifier_lines_iter`
- **File:** `v2/crates/sim-combat/src/compiler/library_tables.rs:15-55`, `v2/crates/sim-combat/src/compiler/library.rs:589-678`
- **v1 Oracle:** `native/fight_core/src/build_compiler.hpp:2010-2014, 2112-2135`
- **Raw Sources:** `R5_N05:P2-03`
- **True Root Cause:** `parse_lib_ward` silently ignores unknown `model` (dropping the ward) and unknown `payload` dtype instead of returning `Err`, and `parse_modifier_lines_iter` omits the v1 `spec.mk == ModKeyId::CostRed && mv.abs() > 1.0` error check.
- **Concrete Fix Spec:** Return `Result<LibWard, String>` from `parse_lib_ward` (failing on unknown `model` or `payload` dtype) and `Result<(Vec<StaticModLine>, Option<EffectDef>), String>` from `parse_modifier_lines_iter` (rejecting `CostRed` with `mv.abs() > 1.0`), propagating `?` in `library_load.rs` and `library.rs`. (Delta: `+10` in `library_tables.rs` -> `300`; `+6` in `library.rs` -> `716` LOC.)

### `RC502-P2-20` [Sub-Lane `2B`: `sim-combat`] — `draw_waves_for_step` Hardcodes `wave_slots = false`, Breaking Ascension Slotted Draws
- **File:** `v2/crates/sim-combat/src/tribulation_rules.rs:198-204`
- **v1 Oracle:** `src/gameplay/tribulation/tribulation_rules.gd:483-516`
- **Raw Sources:** `R5_N05:P2-04` *(companion `sim-session` `god_mode/ops_npc.rs:606` caller routed in `XHANDOFF-P1-14`)*
- **True Root Cause:** Despite being named `draw_waves_for_step`, v2 does not take `step` and hardcodes `wave_slots = false`, causing callers (`ops_npc.rs:606`) to bypass Ascension's `wave_slot == 1..4` ordering.
- **Concrete Fix Spec:** Rename the unslotted helper to `draw_waves` (matching v1 `TribulationRules.draw_waves`) and update `draw_waves_for_step(step: &TribulationStepConfig, pool, wave_count, tribulation_id)` to forward `step.wave_slots` to `draw_waves_slotted`. (Delta: `+6` LOC -> `524` LOC.)

### `RC502-P2-21` [Sub-Lane `2B`: `sim-combat`] — RSS / API: 44 Compiler Signatures Take `&mut Constants` Despite Immutable `intern_tag(&self)`
- **File:** `v2/crates/sim-combat/src/compiler/{build_compile.rs:436, sim_build.rs:36, library.rs:275, library_load.rs, pack_*.rs, raw_*.rs}`, `v2/crates/sim-combat/src/{engine/mod.rs:88, ranking.rs:489,529,624,731, tribulation.rs:421}`
- **Raw Sources:** `R5_X02:P2-01` *(companion `sim-session` clone-removal listed in Cross-Crate Companion Actions)*
- **True Root Cause:** Verified statically: 0 compiler files outside `constants.rs` ever mutate `Constants` (`Constants::intern_tag(&self)` at `types/constants.rs:446` is immutable). Yet `&mut Constants` forces deep `Constants::clone()` on every person compile, every tribulation wave, every `run_fight`, and every `ranking` batch call.
- **Concrete Fix Spec:** Change all compiler functions outside `constants.rs` from `k: &mut Constants` to `k: &Constants`; add `run_fight_arc(pa, pb, k: &Arc<Constants>, ...)` and `_arc` overloads for `run_tribulation` and `ranking` batches (`run_tribulation` reuses one `Arc<Constants>` across all waves instead of cloning per wave in `run_fight`). (Delta: `~+8` LOC across `engine/mod.rs` + `tribulation.rs`, `0` in `sim_build.rs`.)

---

## Verified In-Lane Root Causes — P3 (Low-Severity Edge Cases, Hygiene & Hardening, 18)

### `RC502-P3-01` [Sub-Lane `2A`: `sim-rules`] — `side_tree::trees_for` Does Not Sort Slotted Techniques First
- **File:** `v2/crates/sim-rules/src/dao/side_tree.rs:380-405` (v1: `side_tree.gd:280-302`)
- **Raw Sources:** `R5_N03:P3-01`
- **Root Cause & Fix:** Doc comment promises slotted techniques first (and items sort equipped-first at `:410-414`), but techniques iterate in caller order. Sort techniques by slotted position in `loadout.slotted_cong_phap` first, then unslotted by `tech.key`. (Delta: `+8` LOC -> `765` LOC `<= 780`.)

### `RC502-P3-02` [Sub-Lane `2A`: `sim-rules`] — `tree_ops::rival_cap_conflict_gd` Checks Only Outgoing Edges (Asymmetric)
- **File:** `v2/crates/sim-rules/src/dao/tree_ops.rs:469-479`
- **Raw Sources:** `R5_N03:P3-02`
- **Root Cause & Fix:** Checks only `capability_def(gd, cap_id)`'s `mutually_exclusive_with`/`incompatible` lists without checking reverse edges from `held_caps`. Benign on current symmetric data (`16 <-> 17`), latent on one-sided data. Also scan `held_caps` for any held capability listing `cap_id`. (Delta: `+6` LOC -> `485` LOC.)

### `RC502-P3-03` [Sub-Lane `2A`: `sim-rules`] — Missing Public Doc Comments (`AllocateRequest`, `plan_allocate`) & Unused `_mastery_idx` in `tree_ops.rs`
- **File:** `v2/crates/sim-rules/src/dao/tree_ops.rs:20, 55, 445`
- **Raw Sources:** `R5_H03:P3-3` *(plus `_mastery_idx` from `R5_H03:P3-4`)*
- **Root Cause & Fix:** `pub struct AllocateRequest` and `pub fn plan_allocate` lack rustdoc comments required by `AGENTS.md`, and `find_orphaned_clusters` takes unused `_mastery_idx`. Add doc comments and remove the unused parameter. (Delta: `+3` LOC -> `488` LOC.)

### `RC502-P3-04` [Sub-Lane `2A`: `sim-rules`] — Minor `Breakdown` Source-Label Drifts vs v1 (`stat_sheet_phases.rs` & `traits.rs`)
- **File:** `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:219, 365-374, 575`, `v2/crates/sim-rules/src/character/traits.rs:367` (v1: `stat_sheet.gd:578, 669, 899-907`, `npc_traits.gd:2185-2215`)
- **Raw Sources:** `R5_N03:P3-04` (primary), merged duplicate `R5_H03:P3-6`
- **Root Cause & Fix:** Map `"master" => "sư phụ"`, `"dao_lu" => "đạo lữ"` in `apply_phase6_social_and_halls`; optionally track mastery-sourced effects under `"Đạo Đồ Mastery: ..."` and localize trait kind prefixes if 1:1 VI breakdown labels are targeted. (Delta: `+6` LOC.)

### `RC502-P3-05` [Sub-Lane `2A`: `sim-rules`] — `apply_phase7_items` Empty-`equipped_ids` Fallback Ambiguity
- **File:** `v2/crates/sim-rules/src/character/stat_sheet_phases.rs:446-451`, `v2/crates/sim-rules/src/character/stat_sheet.rs:143`
- **Raw Sources:** `R5_H03:P2-6` *(calibrated to P3: 0 production callers affected; only `rules_core_tests.rs:376` relies on `&[]` fallback)*
- **Root Cause & Fix:** `ctx.equipped_ids.is_empty()` falls back to `items::extract_equipped_ids(person)`, so callers passing non-empty `items` cannot explicitly pass "nothing equipped". Document clearly or migrate to `Option<&'a [String]>` (`None` = extract from `person`, `Some(&[])` = nothing equipped).

### `RC502-P3-06` [Sub-Lane `2A`: `sim-rules`] — Stale Empty-`GameData` `DEFAULT_LL_BASE` Constant in `character/rules.rs`
- **File:** `v2/crates/sim-rules/src/character/rules.rs:201` (live `assets/data/cultivation_realms.json`: `[100, 800, 6000, 50000, 400000]`)
- **Raw Sources:** `R5_H03:P3-1` *(companion `views/character.rs:424` noted in Cross-Crate Companion Actions)*
- **Root Cause & Fix:** Update `DEFAULT_LL_BASE` from `[100.0, 400.0, 1_500.0, 5_000.0, 15_000.0]` to `[100.0, 800.0, 6_000.0, 50_000.0, 400_000.0]`. (Delta: `0` LOC.)

### `RC502-P3-07` [Sub-Lane `2A`: `sim-rules`] — Redundant `.get(&key.to_owned())` `String` Micro-Allocations on `OrdMap<String, _>`
- **File:** `v2/crates/sim-rules/src/character/stat_sheet.rs:590`, `src/character/beasts.rs:422, 431`, `src/crafting/refinery.rs:403, 412`, `src/dao/mod.rs:460`, `src/cultivation/cong_phap.rs:253`
- **Raw Sources:** `R5_X02:P3-01` (primary), merged duplicate `R5_H03:P3-5` *(companion `fight_compile_gear.rs:334, 340` noted in `XHANDOFF-P0-01`)*
- **Root Cause & Fix:** `OrdMap<String, V>::get` accepts `&str` via `Borrow<str>`; replace `.get(&key.to_owned())` / `.get(&stat.to_owned())` with `.get(key)` / `.get(stat)`. (Delta: `0` LOC.)

### `RC502-P3-08` [Sub-Lane `2A`: `sim-rules`] — Phù Bảo `tier < min_realm` Clamp Inconsistency in `talismans.rs`
- **File:** `v2/crates/sim-rules/src/crafting/talismans.rs:72-84, 310-319, 368-382` (v1: `talismans.gd:173-179, 2112`)
- **Raw Sources:** `R5_N04:P3-01`
- **Root Cause & Fix:** `effective_difficulty` clamps `raw_t` up to `min_r` (`2`) while `talismans.gd:176` clamps to `0..=max_r` and `resolve_tier` leaves `0`/`1` unclamped; `plan_draw:369` checks `input.tier > max_tier` without `max_tier.max(min_realm)`. Align `effective_difficulty` to `raw_t.clamp(0, max_r)` and check `input.tier > max_tier.max(min_realm)` in `plan_draw`. (Delta: `+1` LOC -> `569` LOC.)

### `RC502-P3-09` [Sub-Lane `2A`: `sim-rules`] — `slots::controlled_linear` Omits `unslotted` from `slot_of` & Merges `extra_limit` Clamp with `base_slot_bonus_slots`
- **File:** `v2/crates/sim-rules/src/items/slots.rs:452-454, 466-475` (v1: `equip_slots.gd:301, 344-372`)
- **Raw Sources:** `R5_N04:P3-02`
- **Root Cause & Fix:** Insert `result.slot_of.insert(id.clone(), EXTRA_SLOT.to_owned())` for every `pending_extra` item before branching on `usable_extra`, and clamp `let base_limit = (realm_extra + sense_slots + extra_artifact_slots + cap_slots).max(0); let limit = (base_limit + base_slot_bonus_slots).max(0);`. (Delta: `+2` LOC -> `532` LOC.)

### `RC502-P3-10` [Sub-Lane `2A`: `sim-rules`] — Missing `_EN_VOCATIVE_DEFAULTS` Fallback & Whitespace-Only Line Filter in `bilingual*`
- **File:** `v2/crates/sim-rules/src/text/bilingual_address.rs:163-179`, `v2/crates/sim-rules/src/text/bilingual.rs:471-479, 520, 547` (v1: `dialogue_voice.gd:34-48, 224-239, 1098, 1170`)
- **Raw Sources:** `R5_N04:P3-03`
- **Root Cause & Fix:** Add an `en_vocative_default(row, listener_f, same_gender)` table in `bilingual_address.rs` when a partial EN table omits a row, and filter `!s.trim().is_empty()` in `bilingual.rs` `choose`, `bond_lines`, and `world_flag_lines`. (Delta: `+16` in `bilingual_address.rs` -> `283`; `+3` in `bilingual.rs` -> `688`.)

### `RC502-P3-11` [Sub-Lane `2A`: `sim-rules`] — Minor RNG-Salt Format Divergence & `#[allow(clippy::too_many_arguments)]` in `bilingual.rs`
- **File:** `v2/crates/sim-rules/src/text/bilingual.rs:199, 444-447, 484` (v1: `dialogue_voice.gd:433, 474`)
- **Raw Sources:** `R5_H04:P3-03`
- **Root Cause & Fix:** `spouse_slot` / `react_slot` hash `"{slot}|{seed_key}|{verb}"` (omitting `seed_val|season_idx` prefix if cross-engine salt parity is desired), and `render_dialogue_with_meta` carries `#[allow(clippy::too_many_arguments)]`. Bundle `(dl_vi, dl_en, dl_zh, en_meta, zh_meta)` into a context struct to drop the `#[allow]`. (Delta: `~0` LOC.)

### `RC502-P3-12` [Sub-Lane `2A`: `sim-rules`] — `prose_overlay::sanitize` Appends ASCII `'.'` After CJK Fullwidth Punctuation
- **File:** `v2/crates/sim-rules/src/text/prose_overlay.rs:309-311`
- **Raw Sources:** `R5_N04:P3-04`
- **Root Cause & Fix:** Check `if !out.ends_with(['.', '!', '?', '。', '！', '？'])` at `prose_overlay.rs:309`. (Delta: `0` LOC.)

### `RC502-P3-13` [Sub-Lane `2A`: `sim-rules`] — Unreachable Exclusion Branches via `render_event` & Omitted `"leaving"`/`"để lại"` Participle-Coda Dedup
- **File:** `v2/crates/sim-rules/src/text/prose_overlay.rs:126-131, 498-517` (v1: `prose_composer.gd:1458-1510`)
- **Raw Sources:** `R5_H04:P3-04`
- **Root Cause & Fix:** `DRAWN_WAR_EXCLUDED_MARTIAL_CODAS` and `NON_FATAL_BETRAYAL_EXCLUDED_SOMBER_CODAS` are bypassed via `render_event` because `mood_of` routes drawn wars to `"stalemate"` and non-fatal betrayals to `"setback"`; also v1's participle-coda filter (`"leaving"`/`"để lại"`) is not ported. Put `has_participle_leaving` in `prose_tables.rs` and filter matching codas in `pick_directed` when body clauses already carry a participle. (Delta: `+8` in `prose_overlay.rs` -> `~758` LOC `<= 780`, `+12` in `prose_tables.rs`.)

### `RC502-P3-14` [Sub-Lane `2B`: `sim-combat`] — RSS Diet Omission: `compile_sim_build_json` Never Calls `p.shrink_to_fit()`
- **File:** `v2/crates/sim-combat/src/compiler/sim_build.rs:265-273`
- **Raw Sources:** `R5_N05:P3-01` (primary), merged duplicates `R5_H05:P3-3`, `R5_X02:P2-07`
- **Root Cause & Fix:** Unlike `build_compile.rs:693` and `pack_profile.rs:217`, `compile_sim_build_json` omits `p.shrink_to_fit()` before `Ok(p)`, retaining slack capacity in long-lived ladder/soak profiles. Add `p.shrink_to_fit();` immediately before `Ok(p)` at line 272. (Delta: `+1` LOC -> `774` `<= 780`.)

### `RC502-P3-15` [Sub-Lane `2B`: `sim-combat`] — Dropped `Profile.diagram_always` / `Profile.id` Metadata & Ignored Unknown `state_start`
- **File:** `v2/crates/sim-combat/src/compiler/build_finalize.rs:538-555`, `src/compiler/sim_build.rs:47-98`, `src/compiler/pack_profile.rs:314-321` (v1: `fighter_profile_loader.gd:201, 212`, `pack_common.hpp:3533-3541`)
- **Raw Sources:** `R5_N05:P3-02`
- **Root Cause & Fix:** Copy `p.diagram_always = st.diagram_always;` in `build_finalize.rs:540`; set `id: j_str(d, "name").to_owned()` and `diagram_always: j_bool(d, "diagram_always", false)` in `sim_build.rs:47-98`; return `Err(format!("state_start names undefined state: {ss}"))` when `state_index.get(ss)` is `None` in `pack_profile.rs:314-321`. (Delta: `+1` in `build_finalize.rs` -> `747`, `+2` in `sim_build.rs` -> `776` `<= 780`, `+3` in `pack_profile.rs` -> `603`.)

### `RC502-P3-16` [Sub-Lane `2B`: `sim-combat`] — Unchecked Batch Slice Lengths & Profile Indices in `run_pairs_batch` / `run_mirrors_batch`
- **File:** `v2/crates/sim-combat/src/ranking.rs:469-545`
- **Raw Sources:** `R5_N05:P3-03`
- **Root Cause & Fix:** Both functions set `let n = a_idx.len();` and index `b_idx[i]`, `seeds[i]`, `as_a[i]`/`swap_sides[i]`, and `profiles[...]` unchecked inside rayon workers. Clamp `let n = a_idx.len().min(b_idx.len()).min(seeds.len()).min(flags.len());` and bounds-check `profiles.get(...)`. (Delta: `+10` LOC; overall `ranking.rs` stays `~725` LOC after `RC502-P2-18` dedup.)

### `RC502-P3-17` [Sub-Lane `2B`: `sim-combat`] — `DataVal::as_i64` in `tribulation_rules.rs` Does Not Coerce Integral JSON Floats (`1.0`)
- **File:** `v2/crates/sim-combat/src/tribulation_rules.rs:234, 360, 365, 379-381, 498`
- **Raw Sources:** `R5_H05:P3-1`
- **Root Cause & Fix:** Unlike `sim-combat/src/compiler/` JSON readers (which coerce floats via `.as_i64().or_else(|| .as_f64().map(|f| f as i64))`), `tribulation_rules.rs` uses strict `DataVal::as_i64` (benign on live data today, latent if an exporter writes `1.0`). Add a tiny `fn dv_i64(v: &DataVal) -> Option<i64>` helper coercing integral floats. (Delta: `+5` LOC -> `529` LOC.)

### `RC502-P3-18` [Sub-Lane `2B`: `sim-combat`] — Multi-Wave Talisman Stock Fallback Asymmetry When `stock` Is Keyed by `art_id`
- **File:** `v2/crates/sim-combat/src/tribulation.rs:254-261, 302-307, 443-453`
- **Raw Sources:** `R5_H05:P3-2`
- **Root Cause & Fix:** Init (`:254-261`) checks `stock.get(&aid).or_else(|| stock.get(&tpl))` and spend (`:443-453`) falls back to `stock.get_mut(&u.art_id)`, whereas wave-start capping (`:302-307`) checks only `stock.get(tpl)`. Live stock is keyed by template, so this affects only synthetic `art_id`-keyed inputs. Use `stock.get(tpl).or_else(|| stock.get(aid))` at line 302 for symmetry. (Delta: `+1` LOC -> `588` LOC.)

---

## Rejected False Positives & Oracle Corrections (5 Full FPs + 1 Rejected Sub-Claim)

| ID | Raw Finding | Location | Verdict & Line-Level Proof |
|---|---|---|---|
| **`FP-01`** | `R5_H03:P3-8` | `sim-rules/src/character/stat_sheet.rs:396-402` | **REJECTED (Intentional Improvement):** Applying `tree_breakthrough()` log curve in numeric mode matches full-mode `StatSheet::total` accurately (improving over v1 `stat_sheet.gd:1223-1248`'s rough flat sum in `_numeric` mode). Not a defect. |
| **`FP-02`** | `R5_H05:P3-4` | `sim-combat/src/engine/statuses.rs:660-665` | **REJECTED (Exact v1 Parity):** Overwriting `stt.clock` on re-applied `clock_stop` matches v1 `native/fight_core/src/fight_engine.hpp:4776-4779` byte-for-byte. Changing it would break combat parity. |
| **`FP-03`** | `R5_H03:P3-9` | `sim-rules/src/dao/{way.rs, allocator.rs:260-275}` | **REJECTED (Not a Defect):** `CachedAllocMeta` `OnceLock` is a deterministic read-only cache allowed by `v2/clippy.toml`; `WorldDb`-coupled Way helpers belong in `sim-session` (actual `npc_point_split` divergence in `worldgen_cast_builds.rs` is tracked via `XHANDOFF-P1-10`). |
| **`FP-04`** | `R5_H03:P3-7` | `sim-rules/src/cultivation/cong_phap_progress.rs:306-315` | **REJECTED (Required v2 Adaptation):** v1 `Character._init()` pre-allocates `aux_tech = ["", ""]` (len 2), whereas v2 `PersonRecord::default()` sets `aux_tech: Vec::new()` (len 0, `sim-data/src/records_entities.rs:268`). Resizing up to `cfg.aux_slots.max(person.aux_tech.len())` is required so fresh v2 characters can slot auxiliary techniques. |
| **`FP-05`** | `R5_H04:P3-01` | `sim-rules/src/items/slots.rs:434-453` | **REJECTED (Exact v1 Parity):** Both v1 `equip_slots.gd:364-371` (`assign`) and `combat_power.gd:412` (`controlled`) return uncapped `limit = slots.limit` while routing extra items past `1` to `unslotted`/`overflow` (UI capacity display separately uses `runtime_capacity` at `equip_slots.gd:246-249`). Capping `ControlResult::limit` would break v1 parity. |
| **Sub-Claim Rejected** | `R5_X02:P1-10` *(alchemy half only)* | `sim-rules/src/crafting/alchemy.rs:313-328` | **REJECTED (Exact v1 Parity — DO NOT EDIT `alchemy.rs`):** In v1 `alchemy.gd:75-78, 391-395` and `great_projects_perks.gd:1077-1085`, `dan_lo`'s `seat_craft_divider` (`craft_divider_pts`) is a **fee-free `per_stage` passive** that ALWAYS applies when `kiln.active`, whereas `fuel_mult_gp` and `alchemy_rho_bonus` are fee-gated perks. Only the `refinery.rs` half of `R5_X02:P1-10` is a true bug (merged into `RC502-P1-04`, matching `refinery.gd:1690-1691`). |

---

## Cross-Crate Handoffs (`sim-session`, `sim-world`, `assets/data` — 38 Verified + 5 Companion Actions)

> **Routing Notice:** None of the items below belong to Wave 12 sub-lanes `2A` (`sim-rules`) or `2B` (`sim-combat`). All 38 findings were directly verified against live `v2/` files and are routed to the `sim-session`, `sim-world`, or data-hygiene lanes so ZERO findings are dropped.

### Cross-Crate P0 (7 — 3 Compile Blockers + 4 Critical Gameplay/Formula Bugs)

- **`XHANDOFF-P0-01` [`sim-session`]** — Duplicate `cfg_f` / `cfg_f_vec` definitions (`E0428`) at `v2/crates/sim-session/src/views/fight_compile_gear.rs:333-346, 556-568`. *(Raw: `R5_N03:P0-05`, dup `R5_X02:P0-02`.)* Fix: Delete trailing private duplicates at `:556-568` and replace `.get(&key.to_owned())` with `.get(key)` at `:334, 340`.
- **`XHANDOFF-P0-02` [`sim-session`]** — Duplicate `finalize_build_json_extras` / `minimal_sim_build_json` definitions (`E0428`) at `v2/crates/sim-session/src/views/fight_compile_loadout.rs:230-288, 578-633`. *(Raw: `R5_N03:P0-04`, dup `R5_X02:P0-03`.)* Fix: Delete duplicated block at `:575-633`.
- **`XHANDOFF-P0-03` [`sim-session`]** — Wrong arity (3 args instead of 4) calling `sim_rules::dao::capability_param_f64` (`E0061`) at `v2/crates/sim-session/src/actions/abode_formations.rs:83` and `actions/observer.rs:494`. *(Raw: `R5_N03:P0-03`, dup `R5_X02:P0-04`.)* Fix: Pass `2.0` as 4th argument at both sites.
- **`XHANDOFF-P0-04` [`sim-session`]** — Inverted `sanctuary_prep_mult = (1.0 - ho_son_lv * 0.03).clamp(0.7, 1.0)` (`<= 1.0`, 100% dead) in `v2/crates/sim-session/src/actions/turn_cult_trib.rs:178-190, 244-278`; also reads nonexistent `extras["tribulation_bonus_rest_pulses"]`, omits `wave_raw_m_eff` / `sanctuary_m_eff_floor`, and hardcodes `talisman_keep_pct: 0.0`. *(Raw: `R5_X02:P0-06`; companion to `RC502-P1-12`.)* Fix: Derive `sanctuary_prep_mult = (1.0 + (1.0 - backlash_mult)).clamp(1.0, 1.5)` from active `tinh_that` Great Project, pre-attenuate waves via `effective_pool_mult_with_sanctuary` (setting `sanctuary_already_applied: true`), compute `sanctuary_bonus_rest_pulses`, and pass `sheet.total("talisman_keep_pct")`.
- **`XHANDOFF-P0-05` [`sim-session`]** — `handle_craft_pill` (`v2/crates/sim-session/src/actions/economy_craft.rs:137-143`) calls `herbs::equivalents_at` instead of `herbs::value_at`, causing 10x–500x herb over-consumption on element-value recipes. *(Raw: `R5_X02:P0-07`.)* Fix: Call `sim_rules::crafting::herbs::value_at(&hd, row.3, eq_params)`.
- **`XHANDOFF-P0-06` [`sim-session`]** — `op_named_forge` (`v2/crates/sim-session/src/actions/refining.rs:588-592`) writes `"stat": md.key` instead of `"key": md.key` in `ItemRecord.modifiers`, silently dropping 100% of forged named-artifact modifiers (`items/stats.rs:65` reads `"key"`). *(Raw: `R5_X02:P0-08`.)* Fix: Change `"stat"` to `"key"` at `refining.rs:591`.
- **`XHANDOFF-P0-07` [`sim-session`]** — Phù Bảo sealing (`v2/crates/sim-session/src/actions/refining_sealing.rs:181-190, 232-318`) charges `75 LT` instead of `talismans::ink_cost_full` (`7,875 / 45,000 / 270,000 LT`), never rolls `talisman_odds_gd`, and never applies `p.sealing_exhaustion_seasons`. *(Raw: `R5_X02:P0-09`.)* Fix: Escrow via `talismans::ink_cost_full`, roll `talisman_odds_gd` on completion, and set `p.sealing_exhaustion_seasons`.

### Cross-Crate P1 (15)

- **`XHANDOFF-P1-01` [`sim-session`]** — `views/character_sheet.rs:136,152-188` and `views/fight_compile.rs:242,278-311` fold `way_held_effects` into `held_effects` and leave `SheetContext::way_held_effects` empty (`&[]`), misattributing all Way held effects to `ModKind::Tree` / `"Đạo Đồ"`. *(Raw: `R5_H03:P1-2`, dup `R5_X02:P1-01`; companion to `RC502-P1-02`.)*
- **`XHANDOFF-P1-02` [`sim-session`]** — `views/fight_compile.rs:276-310` drops `beast_injured_seasons`, and BOTH `character_sheet.rs:150-190` and `fight_compile.rs:276-310` leave `sect_halls: None` and `hall_defs: None` (all 4 live `province_buildings.json` sect hall stat bonuses are 100% dead). *(Raw: `R5_N03:P1-05`, dups `R5_H03:P2-2`, `R5_X02:P1-02`, `R5_X02:P1-03`.)*
- **`XHANDOFF-P1-03` [`sim-session`]** — `views/fight_companions.rs:501-544`, `views/character_sheet.rs:149-169`, and `views/fight_compile.rs:278-293` compute `ItemSideTree` control via nonlinear `items::controlled` on a `pre_sheet` lacking `side_tree_tech_mods`, diverging from Phase 7 `controlled_linear`. *(Raw: `R5_X02:P1-04`, dups `R5_N03:P2-02`, `R5_H03:P2-1`.)*
- **`XHANDOFF-P1-04` [`sim-session`]** — Four typed `PersonRecord` fields silently read/written only in `extras`: `avatar_way_id` (`actions/dao_helpers.rs:133`, `views/dao_helpers.rs:127`), `family_id` (`views/character_sheet.rs:48`, `views/fight_companions.rs:182`, `views/fight_compile_beast.rs:241`), `bonus_mastery_points` (`actions/dao.rs:272`), and `hoa_than_root_tier` (`actions/turn_cult.rs:434`, `views/lifecycle_codex.rs:677`). *(Raw: `R5_X02:P1-05`, dup `R5_N03:P1-03`.)*
- **`XHANDOFF-P1-05` [`sim-session`]** — `actions/turn_cult.rs:421-462` wraps `hoa_than_root_tier` recording and `extras` cleanup (`breakthrough_talisman_used:...`) inside `if out.deferred`, skipping both on all non-tribulation breakthroughs. *(Raw: `R5_N03:P1-08`.)*
- **`XHANDOFF-P1-06` [`sim-session`]** — `actions/turn_cult_treasures.rs:522-536` `"dao_glimpse_slip"` checks & consumes natural realm glimpse slots instead of checking `ways_unlocked.len() < max_ways` and writing `"slot_key": "slip"` (cf. `turn_cult_rewards.rs:98`, `actions/dao_helpers.rs:121`). *(Raw: `R5_N03:P1-09`.)*
- **`XHANDOFF-P1-07` [`sim-session`]** — Zero production callers invoke `side_tree::refund_item_tree` or `reconcile_orphaned_item_trees` (`actions/turn_cult_manuals.rs:64-85` `discard_bound_artifact` + sale/transfer/destroy/auction paths permanently leak invested item side-tree points). *(Raw: `R5_N03:P1-07`, dups `R5_H03:P2-4`, `R5_X02:P1-07`.)*
- **`XHANDOFF-P1-08` [`sim-world`]** — `build_gen/generator.rs:260-288` (`unspent_tree_points`) sums `"__free_spent__"` metadata as spent shared points instead of calling `side_tree::shared_points_spent_total`, and reads nonexistent `extras["way_points_spent"]` instead of `way::points_spent_total`. *(Raw: `R5_N03:P1-06`, dups `R5_H03:P1-3`, `R5_X02:P1-06`.)*
- **`XHANDOFF-P1-09` [`sim-world`]** — `build_gen/generator.rs:188-195, 233-242` (`generate_for_person` & `refresh_power_impl`) omits `held_effects: &graph.held_effects(...)` from `SheetContext`. *(Raw: `R5_X02:P1-08`.)*
- **`XHANDOFF-P1-10` [`sim-session`]** — `worldgen_cast_builds.rs:562-575` hardcodes `0.25` NPC Dao share (ignoring `gd.dao_constants.npc_dao_share`), omits the `c_dao` cap enforced by `fight_compile_loadout.rs:88-96`, and deducts even when `way_nodes_open` is populated. *(Raw: `R5_X02:P1-09`.)*
- **`XHANDOFF-P1-11` [`sim-session`]** — `actions/refining.rs:195-209, 364, 549, 680-716`, `actions/refining_talisman.rs:165-170, 339`, `actions/economy_craft.rs:179-182`: `active_kiln_quote` turns 0-fuel breakthrough pills into `1 + 50 = 51 LT`, refining actions bypass `compute_fuel` with toy linear formulas, violate `OP_COMMISSION` kiln exemption, and zero furnace/rho/divider odds inputs in `compute_refine_odds`. *(Raw: `R5_X02:P1-11`.)*
- **`XHANDOFF-P1-12` [`sim-session`]** — `actions/refining_talisman.rs:244-249` clamps `next_grade.min(3)` on 4-element `grade_power_mults_from_gd`, giving Grade 3 -> Grade 4 (Cực Phẩm) `1.05x` instead of `3.0 / 2.2 = 1.364x` (`grade_power_mult`). *(Raw: `R5_X02:P1-12`.)*
- **`XHANDOFF-P1-13` [`sim-session`]** — `actions/economy_craft.rs:34-47, 207-210, 349-351`: reads raw `elements["hoa"]` & raw `ngo_tinh`, hardcodes `+8.0` kiln bonus into `alchemy_success`, queries nonexistent stat `"seat_craft_divider_pts"`, and passes `None` to `talismans::fight_stock_cap(None, gd)`. *(Raw: `R5_X02:P1-13`.)*
- **`XHANDOFF-P1-14` [`sim-session`]** — Tribulation & breakthrough secondary seams: `actions/turn_cult.rs:348-391` hardcodes `tinh_that_pp = 0.0`, `pavilion_backlash_mult = 1.0`, `protector = None`; `actions/turn_cult_trib.rs:146-152, 215-221, 296-318` passes `setup_h = 0`, auto-arms unslotted Phù Bảo, and deducts talismans without checking `ded.tier`; `god_mode/ops_npc.rs:606` calls unslotted `draw_waves_for_step`. *(Raw: `R5_X02:P1-14`, dup `R5_N03:P2-07`; companion to `RC502-P2-20`.)*
- **`XHANDOFF-P1-15` [`sim-session`]** — `actions/turn_cult_treasures.rs:240-251, 310-322` (`targeted_purity` & `add_element` new-root branch) mutate `p.linh_can["elements"]` without calling `rs.recompute_derived(&meta)` to refresh derived variant purities. *(Raw: `R5_X02:P1-15`.)*

### Cross-Crate P2 (10)

- **`XHANDOFF-P2-01` [`sim-world`]** — Zero production callers invoke `allocate_npc_masteries_scored` (`build_gen/generator.rs:160-200`), so Kim Đan+ NPCs receive 0 Cluster Masteries. *(Raw: `R5_N03:P2-03`.)*
- **`XHANDOFF-P2-02` [`sim-session`]** — `ticker/helpers.rs:178-221` (`mortal_pre_tick`) bypasses `character::rules::{dan_doc_decay, herb_growth}`, ignoring Thủy/Mộc purity, sheet modifiers, and `Alchemist's Heart`. *(Raw: `R5_N03:P2-04`.)*
- **`XHANDOFF-P2-03` [`sim-session`]** — `views/character_sheet.rs:228-260` (`build_set_bonuses`) deduplicates by item instance ID instead of `named` template ID, double-counting duplicate named pieces toward set thresholds (`stat_sheet.gd:773-782`). *(Raw: `R5_H03:P2-3`.)*
- **`XHANDOFF-P2-04` [`sim-session`]** — RSS / hot-path: `views/fight_compile.rs:162-171, 313-330` (`build_full_sheet`) builds and discards complete combat build JSON on every cultivation tick/action. *(Raw: `R5_X02:P2-02`.)*
- **`XHANDOFF-P2-05` [`sim-session`]** — RSS / hot-path: `views/character_sheet.rs:95-147, 196-207` (`build_full_character_sheet`) rebuilds all 6 static graphs/tables on every call and scans `db.living()` twice. *(Raw: `R5_X02:P2-03`.)*
- **`XHANDOFF-P2-06` [`sim-world`]** — RSS / cache: `BUILD_GEN_CACHE` (`build_gen/generator.rs:18-92`) heap-allocates `format!("{nb:?}")` on every lookup, deep-clones `(AllocatorConfig, Option<TraitEffects>)` on hit, and has no clear hook. *(Raw: `R5_X02:P2-05`.)*
- **`XHANDOFF-P2-07` [`sim-session`]** — RSS / dead clone: `actions/turn_cult_items.rs:16-33, 233-240` (`apply_pill`) clones all owned `ItemRecord`s into dead `_owned_items`. *(Raw: `R5_X02:P2-06`.)*
- **`XHANDOFF-P2-08` [`sim-world`]** — `build_gen/generator.rs:384-422` (`sync_natal_pause`) does O(N_world_items) scans inside loop, hardcodes `[2,3,4,5,6]`, and skips `Value::Object` `equipped`. *(Raw: `R5_X02:P2-08`.)*
- **`XHANDOFF-P2-09` [`sim-world`]** — `build_gen/preflight.rs:157-170` `only_tag` stripping omits canonical tag alias resolution (`saber <-> sword`, `heavy <-> slow`). *(Raw: `R5_X02:P2-09`.)*
- **`XHANDOFF-P2-10` [`sim-session`]** — `actions/turn_cult_manuals.rs:59-64` (`discard_bound_artifact`) checks `snap.extras["unique"]` without checking typed `snap.unique == Some(true)`. *(Raw: `R5_X02:P2-11`.)*

### Cross-Crate P3 (6)

- **`XHANDOFF-P3-01` [`sim-session`]** — Dead `way_rival_conflict(..., wg.start_id)` checks at `actions/dao.rs:612` and `actions/turn_cult_treasures.rs:514` (`start_id` is always kind `"S"`, never `"K"`). *(Raw: `R5_N03:P3-03`.)*
- **`XHANDOFF-P3-02` [`sim-world`]** — `build_gen/generator.rs:169` & `build_gen/mod.rs:51` hardcode `AllocProfile::npc_default(realm_u, false)`. *(Raw: `R5_N03:P3-05`.)*
- **`XHANDOFF-P3-03` [`sim-session`]** — `TechEntryView::side_tree_template` hardcoded to `None` in `views/fight_companions.rs:360` & `views/dao_helpers.rs:67`. *(Raw: `R5_N03:P3-06`.)*
- **`XHANDOFF-P3-04` [`sim-session`]** — Unused `get_or_compile_combat_env` re-export in `views/fight.rs:8` & dead clone helper at `views/fight_compile.rs:118-121`. *(Raw: `R5_X02:P3-02`.)*
- **`XHANDOFF-P3-05` [`sim-session`]** — Dead legacy `p.extras.shift_remove("bare_attempts")` at `actions/turn_cult.rs:454` (typed `p.bare_attempts` already reset in `attempt.rs:298`). *(Raw: `R5_X02:P3-03`.)*
- **`XHANDOFF-P3-06` [`assets/data` hygiene]** — Working-tree CRLF in 8 JSON files (`crafting_refining.json`, `items_artifacts.json`, `items_herbs.json`, `items_recipes.json`, `items_sets.json`, `creatures_linh_thu.json`, `creatures_linh_trung.json`, `l10n/zh_CN/npc_dialogue_lines.json`) despite `.gitattributes` `assets/data/**/*.json text eol=lf`. *(Raw: `R5_H04:P3-05`.)*

### Companion Caller Actions Linked to In-Lane `2A`/`2B` Fixes (5)
1. **For `RC502-P1-03` (`sim-session/src/actions/dao.rs:240-250`):** When `plan.caps_removed` contains Cap #6 (`CongPhapConfig::from_game_data(gd).second_main_capability`), clear `person.second_tech = None`.
2. **For `RC502-P2-02` (`sim-session/src/views/{character_sheet.rs,fight_compile.rs}`):** Collect dormant `"f:<id>"` entries from the person's home abode record and pass them via `SheetContext::dormant_formations`.
3. **For `RC502-P2-05` (`sim-session/src/actions/dao.rs:607`):** Pass slotted `tech_kinds` into `meets_requirement_with_techs` when unlocking a Way.
4. **For `RC502-P2-21` (`sim-session/src/{views/fight_compile.rs:143, actions/turn_cult_trib.rs:180, god_mode/ops_npc.rs:615, soak_runner_ratings.rs:549, ticker/gd_bridge.rs:247}`):** Remove redundant `let mut k_local = k.clone();` / `let mut kb = (*k).clone();` once `sim-combat` compilers accept `&Constants`.
5. **For `RC502-P3-06` (`sim-session/src/views/character.rs:424`):** Update stale empty-`GameData` `DEFAULT_LL_BASE` fallback `[100, 400, 1600, 6400, 25600]` to `[100, 800, 6000, 50000, 400000]`.

---

## Complete 134-Item Raw Finding Disposition Ledger

| Report | Raw ID | Disposition | Target ID | Lane / Crate |
|---|---|---|---|---|
| `R5_N03` | `P0-01` | Primary Root Cause | `RC502-P0-01` | `2A` (`sim-rules`) |
| `R5_N03` | `P0-02` | Primary Root Cause | `RC502-P0-02` | `2A` (`sim-rules`) |
| `R5_N03` | `P0-03` | Cross-Crate Handoff | `XHANDOFF-P0-03` | `sim-session` |
| `R5_N03` | `P0-04` | Cross-Crate Handoff | `XHANDOFF-P0-02` | `sim-session` |
| `R5_N03` | `P0-05` | Cross-Crate Handoff | `XHANDOFF-P0-01` | `sim-session` |
| `R5_N03` | `P1-01` | Primary Root Cause | `RC502-P1-01` | `2A` (`sim-rules`) |
| `R5_N03` | `P1-02` | Primary Root Cause | `RC502-P1-02` | `2A` (`sim-rules`) |
| `R5_N03` | `P1-03` | Duplicate Merged | `XHANDOFF-P1-04` | `sim-session` |
| `R5_N03` | `P1-04` | Primary Root Cause | `RC502-P1-03` | `2A` (`sim-rules`) |
| `R5_N03` | `P1-05` | Cross-Crate Handoff | `XHANDOFF-P1-02` | `sim-session` |
| `R5_N03` | `P1-06` | Cross-Crate Handoff | `XHANDOFF-P1-08` | `sim-world` |
| `R5_N03` | `P1-07` | Cross-Crate Handoff | `XHANDOFF-P1-07` | `sim-session` |
| `R5_N03` | `P1-08` | Cross-Crate Handoff | `XHANDOFF-P1-05` | `sim-session` |
| `R5_N03` | `P1-09` | Cross-Crate Handoff | `XHANDOFF-P1-06` | `sim-session` |
| `R5_N03` | `P2-01` | Primary Root Cause (Oracle-Corrected) | `RC502-P2-02` | `2A` (`sim-rules`) |
| `R5_N03` | `P2-02` | Duplicate Merged | `XHANDOFF-P1-03` | `sim-session` |
| `R5_N03` | `P2-03` | Cross-Crate Handoff | `XHANDOFF-P2-01` | `sim-world` |
| `R5_N03` | `P2-04` | Cross-Crate Handoff | `XHANDOFF-P2-02` | `sim-session` |
| `R5_N03` | `P2-05` | Primary Root Cause | `RC502-P2-03` | `2A` (`sim-rules`) |
| `R5_N03` | `P2-06` | Primary Root Cause | `RC502-P2-05` | `2A` (`sim-rules`) |
| `R5_N03` | `P2-07` | Duplicate Merged | `XHANDOFF-P1-14` | `sim-session` |
| `R5_N03` | `P2-08` | Primary Root Cause | `RC502-P2-06` | `2A` (`sim-rules`) |
| `R5_N03` | `P3-01` | Primary Root Cause | `RC502-P3-01` | `2A` (`sim-rules`) |
| `R5_N03` | `P3-02` | Primary Root Cause | `RC502-P3-02` | `2A` (`sim-rules`) |
| `R5_N03` | `P3-03` | Cross-Crate Handoff | `XHANDOFF-P3-01` | `sim-session` |
| `R5_N03` | `P3-04` | Primary Root Cause | `RC502-P3-04` | `2A` (`sim-rules`) |
| `R5_N03` | `P3-05` | Cross-Crate Handoff | `XHANDOFF-P3-02` | `sim-world` |
| `R5_N03` | `P3-06` | Cross-Crate Handoff | `XHANDOFF-P3-03` | `sim-session` |
| `R5_H03` | `P0-1` | Duplicate Merged | `RC502-P0-01` | `2A` (`sim-rules`) |
| `R5_H03` | `P1-1` | Duplicate Merged | `RC502-P1-01` | `2A` (`sim-rules`) |
| `R5_H03` | `P1-2` | Cross-Crate Handoff | `XHANDOFF-P1-01` | `sim-session` |
| `R5_H03` | `P1-3` | Duplicate Merged | `XHANDOFF-P1-08` | `sim-world` |
| `R5_H03` | `P2-1` | Duplicate Merged | `XHANDOFF-P1-03` | `sim-session` |
| `R5_H03` | `P2-2` | Duplicate Merged | `XHANDOFF-P1-02` | `sim-session` |
| `R5_H03` | `P2-3` | Cross-Crate Handoff | `XHANDOFF-P2-03` | `sim-session` |
| `R5_H03` | `P2-4` | Duplicate Merged | `XHANDOFF-P1-07` | `sim-session` |
| `R5_H03` | `P2-5` | Primary Root Cause | `RC502-P2-07` | `2A` (`sim-rules`) |
| `R5_H03` | `P2-6` | Primary Root Cause (P2->P3) | `RC502-P3-05` | `2A` (`sim-rules`) |
| `R5_H03` | `P2-7` | Primary Root Cause | `RC502-P2-08` | `2A` (`sim-rules`) |
| `R5_H03` | `P3-1` | Primary Root Cause | `RC502-P3-06` | `2A` (`sim-rules`) |
| `R5_H03` | `P3-2` | Duplicate Merged | `RC502-P2-05` | `2A` (`sim-rules`) |
| `R5_H03` | `P3-3` | Primary Root Cause | `RC502-P3-03` | `2A` (`sim-rules`) |
| `R5_H03` | `P3-4` | Duplicate Merged | `RC502-P2-02` | `2A` (`sim-rules`) |
| `R5_H03` | `P3-5` | Duplicate Merged | `RC502-P3-07` | `2A` (`sim-rules`) |
| `R5_H03` | `P3-6` | Duplicate Merged | `RC502-P3-04` | `2A` (`sim-rules`) |
| `R5_H03` | `P3-7` | False Positive | `FP-04` | Rejected |
| `R5_H03` | `P3-8` | False Positive | `FP-01` | Rejected |
| `R5_H03` | `P3-9` | False Positive | `FP-03` | Rejected |
| `R5_N04` | `P0-01` | Primary Root Cause | `RC502-P0-03` | `2A` (`sim-rules`) |
| `R5_N04` | `P0-02` | Primary Root Cause | `RC502-P0-04` | `2A` (`sim-rules`) |
| `R5_N04` | `P1-01` | Primary Root Cause | `RC502-P1-04` | `2A` (`sim-rules`) |
| `R5_N04` | `P1-02` | Primary Root Cause | `RC502-P1-05` | `2A` (`sim-rules`) |
| `R5_N04` | `P1-03` | Primary Root Cause | `RC502-P1-06` | `2A` (`sim-rules`) |
| `R5_N04` | `P1-04` | Primary Root Cause | `RC502-P1-07` | `2A` (`sim-rules`) |
| `R5_N04` | `P2-01` | Primary Root Cause | `RC502-P2-09` | `2A` (`sim-rules`) |
| `R5_N04` | `P2-02` | Duplicate Merged | `RC502-P1-08` | `2A` (`sim-rules`) |
| `R5_N04` | `P2-03` | Primary Root Cause | `RC502-P2-12` | `2A` (`sim-rules`) |
| `R5_N04` | `P2-04` | Primary Root Cause | `RC502-P2-13` | `2A` (`sim-rules`) |
| `R5_N04` | `P2-05` | Primary Root Cause | `RC502-P2-14` | `2A` (`sim-rules`) |
| `R5_N04` | `P2-06` | Primary Root Cause | `RC502-P2-17` | `2A` (`sim-rules`) |
| `R5_N04` | `P2-07` | Primary Root Cause | `RC502-P2-01` | `2A` (`sim-rules`) |
| `R5_N04` | `P3-01` | Primary Root Cause | `RC502-P3-08` | `2A` (`sim-rules`) |
| `R5_N04` | `P3-02` | Primary Root Cause | `RC502-P3-09` | `2A` (`sim-rules`) |
| `R5_N04` | `P3-03` | Primary Root Cause | `RC502-P3-10` | `2A` (`sim-rules`) |
| `R5_N04` | `P3-04` | Primary Root Cause | `RC502-P3-12` | `2A` (`sim-rules`) |
| `R5_N04` | `P3-05` | Duplicate Merged | `RC502-P2-01` | `2A` (`sim-rules`) |
| `R5_H04` | `P1-01` | Duplicate Merged | `RC502-P1-05` | `2A` (`sim-rules`) |
| `R5_H04` | `P1-02` | Duplicate Merged (P1->P2) | `RC502-P2-01` | `2A` (`sim-rules`) |
| `R5_H04` | `P1-03` | Primary Root Cause | `RC502-P1-08` | `2A` (`sim-rules`) |
| `R5_H04` | `P1-04` | Primary Root Cause | `RC502-P1-09` | `2A` (`sim-rules`) |
| `R5_H04` | `P2-01` | Primary Root Cause | `RC502-P2-15` | `2A` (`sim-rules`) |
| `R5_H04` | `P2-02` | Primary Root Cause | `RC502-P2-16` | `2A` (`sim-rules`) |
| `R5_H04` | `P2-03` | Primary Root Cause | `RC502-P2-10` | `2A` (`sim-rules`) |
| `R5_H04` | `P2-04` | Primary Root Cause | `RC502-P2-11` | `2A` (`sim-rules`) |
| `R5_H04` | `P2-05` | Duplicate Merged | `RC502-P2-01` | `2A` (`sim-rules`) |
| `R5_H04` | `P3-01` | False Positive | `FP-05` | Rejected |
| `R5_H04` | `P3-02` | Duplicate Merged | `RC502-P2-13` | `2A` (`sim-rules`) |
| `R5_H04` | `P3-03` | Primary Root Cause | `RC502-P3-11` | `2A` (`sim-rules`) |
| `R5_H04` | `P3-04` | Primary Root Cause | `RC502-P3-13` | `2A` (`sim-rules`) |
| `R5_H04` | `P3-05` | Cross-Crate Handoff | `XHANDOFF-P3-06` | `assets/data` |
| `R5_N05` | `P0-01` | Primary Root Cause | `RC502-P0-05` | `2B` (`sim-combat`) |
| `R5_N05` | `P1-01` | Primary Root Cause | `RC502-P1-10` | `2B` (`sim-combat`) |
| `R5_N05` | `P1-02` | Primary Root Cause | `RC502-P1-11` | `2B` (`sim-combat`) |
| `R5_N05` | `P2-01` | Duplicate Merged | `RC502-P1-12` | `2B` (`sim-combat`) |
| `R5_N05` | `P2-02` | Primary Root Cause | `RC502-P2-18` | `2B` (`sim-combat`) |
| `R5_N05` | `P2-03` | Primary Root Cause | `RC502-P2-19` | `2B` (`sim-combat`) |
| `R5_N05` | `P2-04` | Primary Root Cause | `RC502-P2-20` | `2B` (`sim-combat`) |
| `R5_N05` | `P3-01` | Primary Root Cause | `RC502-P3-14` | `2B` (`sim-combat`) |
| `R5_N05` | `P3-02` | Primary Root Cause | `RC502-P3-15` | `2B` (`sim-combat`) |
| `R5_N05` | `P3-03` | Primary Root Cause | `RC502-P3-16` | `2B` (`sim-combat`) |
| `R5_H05` | `P1-1` | Primary Root Cause | `RC502-P1-12` | `2B` (`sim-combat`) |
| `R5_H05` | `P2-1` | Duplicate Merged | `RC502-P2-18` | `2B` (`sim-combat`) |
| `R5_H05` | `P3-1` | Primary Root Cause | `RC502-P3-17` | `2B` (`sim-combat`) |
| `R5_H05` | `P3-2` | Primary Root Cause | `RC502-P3-18` | `2B` (`sim-combat`) |
| `R5_H05` | `P3-3` | Duplicate Merged | `RC502-P3-14` | `2B` (`sim-combat`) |
| `R5_H05` | `P3-4` | False Positive | `FP-02` | Rejected |
| `R5_X02` | `P0-01` | Duplicate Merged | `RC502-P0-01` | `2A` (`sim-rules`) |
| `R5_X02` | `P0-02` | Duplicate Merged | `XHANDOFF-P0-01` | `sim-session` |
| `R5_X02` | `P0-03` | Duplicate Merged | `XHANDOFF-P0-02` | `sim-session` |
| `R5_X02` | `P0-04` | Duplicate Merged | `XHANDOFF-P0-03` | `sim-session` |
| `R5_X02` | `P0-05` | Duplicate Merged (P0->P1) | `RC502-P1-01` | `2A` (`sim-rules`) |
| `R5_X02` | `P0-06` | Cross-Crate Handoff | `XHANDOFF-P0-04` | `sim-session` |
| `R5_X02` | `P0-07` | Cross-Crate Handoff | `XHANDOFF-P0-05` | `sim-session` |
| `R5_X02` | `P0-08` | Cross-Crate Handoff | `XHANDOFF-P0-06` | `sim-session` |
| `R5_X02` | `P0-09` | Cross-Crate Handoff | `XHANDOFF-P0-07` | `sim-session` |
| `R5_X02` | `P1-01` | Duplicate Merged | `XHANDOFF-P1-01` | `sim-session` |
| `R5_X02` | `P1-02` | Duplicate Merged | `XHANDOFF-P1-02` | `sim-session` |
| `R5_X02` | `P1-03` | Duplicate Merged | `XHANDOFF-P1-02` | `sim-session` |
| `R5_X02` | `P1-04` | Cross-Crate Handoff | `XHANDOFF-P1-03` | `sim-session` |
| `R5_X02` | `P1-05` | Cross-Crate Handoff | `XHANDOFF-P1-04` | `sim-session` |
| `R5_X02` | `P1-06` | Duplicate Merged | `XHANDOFF-P1-08` | `sim-world` |
| `R5_X02` | `P1-07` | Duplicate Merged | `XHANDOFF-P1-07` | `sim-session` |
| `R5_X02` | `P1-08` | Cross-Crate Handoff | `XHANDOFF-P1-09` | `sim-world` |
| `R5_X02` | `P1-09` | Cross-Crate Handoff | `XHANDOFF-P1-10` | `sim-session` |
| `R5_X02` | `P1-10` | Duplicate Merged (`alchemy` sub-claim Rejected) | `RC502-P1-04` | `2A` (`sim-rules`) |
| `R5_X02` | `P1-11` | Cross-Crate Handoff | `XHANDOFF-P1-11` | `sim-session` |
| `R5_X02` | `P1-12` | Cross-Crate Handoff | `XHANDOFF-P1-12` | `sim-session` |
| `R5_X02` | `P1-13` | Cross-Crate Handoff | `XHANDOFF-P1-13` | `sim-session` |
| `R5_X02` | `P1-14` | Cross-Crate Handoff | `XHANDOFF-P1-14` | `sim-session` |
| `R5_X02` | `P1-15` | Cross-Crate Handoff | `XHANDOFF-P1-15` | `sim-session` |
| `R5_X02` | `P2-01` | Primary Root Cause | `RC502-P2-21` | `2B` (`sim-combat`) |
| `R5_X02` | `P2-02` | Cross-Crate Handoff | `XHANDOFF-P2-04` | `sim-session` |
| `R5_X02` | `P2-03` | Cross-Crate Handoff | `XHANDOFF-P2-05` | `sim-session` |
| `R5_X02` | `P2-04` | Primary Root Cause | `RC502-P2-04` | `2A` (`sim-rules`) |
| `R5_X02` | `P2-05` | Cross-Crate Handoff | `XHANDOFF-P2-06` | `sim-world` |
| `R5_X02` | `P2-06` | Cross-Crate Handoff | `XHANDOFF-P2-07` | `sim-session` |
| `R5_X02` | `P2-07` | Duplicate Merged (P2->P3) | `RC502-P3-14` | `2B` (`sim-combat`) |
| `R5_X02` | `P2-08` | Cross-Crate Handoff | `XHANDOFF-P2-08` | `sim-world` |
| `R5_X02` | `P2-09` | Cross-Crate Handoff | `XHANDOFF-P2-09` | `sim-world` |
| `R5_X02` | `P2-10` | Duplicate Merged | `RC502-P2-03` | `2A` (`sim-rules`) |
| `R5_X02` | `P2-11` | Cross-Crate Handoff | `XHANDOFF-P2-10` | `sim-session` |
| `R5_X02` | `P3-01` | Primary Root Cause | `RC502-P3-07` | `2A` (`sim-rules`) |
| `R5_X02` | `P3-02` | Cross-Crate Handoff | `XHANDOFF-P3-04` | `sim-session` |
| `R5_X02` | `P3-03` | Cross-Crate Handoff | `XHANDOFF-P3-05` | `sim-session` |
