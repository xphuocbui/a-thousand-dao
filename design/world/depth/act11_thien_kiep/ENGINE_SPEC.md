# Act XI: Heavenly Tribulation (Thiên Kiếp) — Engine, L10n & UI Spec (`ENGINE_SPEC.md`)

- **Authority:** `@tk-engine` (Engine, L10n & UI Engineer)
- **Wave 1 Deliverable:** Strictly read-only audit + Wave 3 implementation specification (zero `src/` or `tests/` edits in Wave 1).
- **Coordinates With:** `PACK_SCHEMA.md` (`@tk-merger`), `BUILD_SPEC.md` (`@tk-build-smith`), `CANON_HOOKS.md` (`@tk-lore-advisor`), `XIANXIA_GUIDE.md` (`@tk-xianxia-expert`), `RUBRIC_TRIBULATION.md` (`@tk-critic-builds`), `RUBRIC_PROSE.md` (`@tk-critic-prose`).
- **Governing Docs:** `design/gdd/thien-kiep.md` (AC-TK-01..83), `design/gdd/localization.md` (Rules 1–13, Formulas F1–F6), `docs/architecture/adr-0005-tooltip-layer.md`, `docs/architecture/adr-0006-frontend-rule.md`, `docs/architecture/adr-0010-string-externalization.md`.

---

## 1. Backward-Compatible `TribulationRules`, `TribulationRunner` & `TribulationHarness` Upgrades

### 1.1 Per-Step Overrides with Top-Level Fallbacks (`src/gameplay/tribulation/tribulation_rules.gd`)

Currently `TribulationRules.lint()` (`tribulation_rules.gd:265-427`) and `TribulationRunner.run()` (`tribulation_runner.gd:39-65`) read `pool_ramp`, `bm_max`, `rest_pulses`, `pool_target`, `tempered_buff_w`, `baseline_ref`, and `targets` exclusively from top-level keys of `assets/data/tribulation_rules.json`. That blocks having a 2-wave Core Formation -> Nascent Soul step (`ket_dan_to_nguyen_anh`, R2 baseline) coexist with a 3-wave Nascent Soul -> Deity Transformation step (`nguyen_anh_to_hoa_than`, R3 baseline).

**Wave 3 Upgrade — Pure Helper API on `TribulationRules`:**

Add six deterministic, side-effect-free resolution helpers. **Precedence order is strictly `rules_override` > `step` > top-level `rules` > default** so every existing `AC-TK-68..79` unit test passing `rules_override` (e.g. `{"pool_ramp": 0.99}`, `{"bm_max": 1.6}`, `{"wave_count": 6}`, `{"stall_time": 30.0}`) overrides step-level config cleanly without breaking any fixture:

| Helper Signature | Resolution Order | Default |
|---|---|---|
| `step_pool_ramp(rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}) -> float` | `rules_override["pool_ramp"]` > `step["pool_ramp"]` > `rules["pool_ramp"]` | `1.5` |
| `step_bm_max(rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}) -> float` | `rules_override["bm_max"]` > `step["bm_max"]` > `rules["bm_max"]` | `1.5` |
| `step_tempered_buff_w(rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}) -> float` | `rules_override["tempered_buff_w"]` > `step["tempered_buff_w"]` > `rules["tempered_buff_w"]` | `60.0` |
| `step_baseline_ref(rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}) -> Dictionary` | `rules_override["baseline_ref"]` > `step["baseline_ref"]` (non-empty `Dictionary`) > `rules["baseline_ref"]` | `{"off": 1500.0, "ehp": 9400.0}` |
| `step_pool_target(rules: Dictionary, step: Dictionary, rules_override: Dictionary = {}) -> int` | `rules_override["pool_target"]` > `step["pool_target"]` > `rules["pool_target"]` | `6` |
| `step_targets(gd: GameData, step_id: String = "", rules_override: Dictionary = {}) -> Dictionary` | Top-level `rules["targets"]` shallow-merged with `step_by_id(gd, step_id)["targets"]` (when `step_id != ""`), then shallow-merged with `rules_override["targets"]` | `{}` |

**Exact changes inside `TribulationRules.lint()` (`tribulation_rules.gd:265-427`):**
1. Keep global top-level sanity checks (`pool_ramp >= 1.0`, `bm_max >= 1.0`, `bm_max <= pool_ramp`, `wave_count >= 1`, `bm_max * wave_multiplier(pool_ramp, wave_count) <= m_cap`) for backward compatibility when `tribulation_steps` is empty or omits per-step keys.
2. Inside `for step in steps:`:
   - Resolve `s_ramp := step_pool_ramp(rules, step, rules_override)`
   - Resolve `s_bm_max := step_bm_max(rules, step, rules_override)`
   - Resolve `s_buff_w := step_tempered_buff_w(rules, step, rules_override)`
   - Resolve `s_ref := step_baseline_ref(rules, step, rules_override)` -> `s_ref_off := float(s_ref.get("off", 1500.0))`, `s_ref_ehp := float(s_ref.get("ehp", 9400.0))`, `s_ref_f := s_ref_off * s_ref_ehp`
   - Resolve `s_pool_target := step_pool_target(rules, step, rules_override)`
   - Validate per-step bounds:
     - `s_ramp >= 1.0 - EPS`
     - `s_bm_max >= 1.0 - EPS` and `s_bm_max <= s_ramp + EPS`
     - `step_waves >= 1` and `s_bm_max * wave_multiplier(s_ramp, step_waves) <= m_cap + EPS`
     - `s_ref_off > 0.0` and `s_ref_ehp > 0.0`
     - `s_buff_w > 0.0`
   - Validate `tempered_buff` total W cost against `s_buff_w` (AC-TK-79).
   - For each boss in `step_pool`:
     - Validate `boss_pool_mult` in `[1.0, s_bm_max]` (AC-TK-68).
     - Compute `r_b = (off_est * ehp_est) / s_ref_f` and check `[band_min, band_max]` (AC-TK-70).
     - Compute `m_eff_last = effective_pool_mult(mult, s_ramp, step_waves, m_cap).m_eff` and `kill_t = (ehp_est * m_eff_last) / s_ref_off <= stall_time` (AC-TK-71).
   - Check `step_pool.size() >= s_pool_target` before enforcing `kind_share_max` (AC-TK-77).
3. **CRITICAL BUG FIX in `TribulationRules._template_exists()` (`tribulation_rules.gd:532-536`):**
   - **Found bug:** Line 533 reads `gd.file("items_cong_phap").get("techniques", [])`, but `assets/data/items_cong_phap.json` stores authored manuals under `"templates"` (matching `game_session.gd:8765` and `tools/l10n/lint_strings.py:575`). Currently **every** `cong_phap` reward fails `_template_exists()`!
   - **Fix:** Scan `gd.file("items_cong_phap").get("templates", [])` first, falling back to `.get("techniques", [])` only if `"templates"` is empty (preserves any synthetic test fixture).
4. **Optional 2nd param on `TribulationRules.roll_target()` (`tribulation_rules.gd:94-95`):**
   - Change signature from `roll_target(p_t_ref: float)` to `roll_target(p_t_ref: float, overall_target: float = 0.20) -> float: return overall_target / maxf(p_t_ref, overall_target)`.
   - 100% backward compatible with all `AC-TK-62` callers (`roll_target(0.90) == 0.22222`).

**Exact changes inside `TribulationRunner.run()` (`tribulation_runner.gd:39-380`):**
1. Line 62 (`pool_ramp`): read `TribulationRules.step_pool_ramp(rules, step, overrides)` so Step 1's per-step `pool_ramp` (e.g. `1.35`) is actually applied during combat, while `rules_override.pool_ramp` (as in `tribulation_formulas_test.gd:92`) still wins!
2. Line 64 (`rest_pulses`): read `params["rest_pulses"]` > `overrides["rest_pulses"]` > `step["rest_pulses"]` > `rules["rest_pulses"]` (default `8`).
3. Lines 339–342 (`tempered_buff`): compute `var step_buff_w: float = TribulationRules.step_tempered_buff_w(rules, step, overrides)`. When `survived` and `tempered_buff` is non-empty, stamp `tempered_buff["budget_w"] = step_buff_w` (if not already present) and include `"tempered_buff_w": step_buff_w` on the top-level result dict so `TribulationScreen` and `TerminalViews` display the exact step W budget (`36 W` / `40 W` / `60 W`) instead of hardcoding `60 W`.
4. Line 797 (`_dedup_rewards(beaten_bosses)`): stamp `"boss_id": str(b.get("id", ""))` onto each duplicated reward dictionary (when absent). This enables live Tier-2 L10n lookup of `reward_label` on `TribulationScreen` reward choice cards across locale switches with zero `GameSession` queries.
5. Pass `step_name` / `step_lore` fallbacks cleanly on `tk` result (`step_name`: `str(step.get("name", ""))`) if present, while keeping `step_id` as the canonical key for `Loc` overlay resolution.

**Exact changes inside `TribulationHarness.evaluate_targets()` (`tribulation_harness.gd:80-111`):**
- Change signature from `evaluate_targets(gd: GameData, edge_results: Array, base_results: Array)` to:
  ```gdscript
  static func evaluate_targets(
      gd: GameData, edge_results: Array, base_results: Array, step_id: String = ""
  ) -> Dictionary:
  ```
- Replace line 81 (`var targets: Dictionary = TribulationRules.config(gd).get("targets", {})`) with:
  ```gdscript
  var targets: Dictionary = TribulationRules.step_targets(gd, step_id)
  ```
- Existing 3-argument callers pass `step_id == ""` -> resolves top-level `rules.targets` identically to before. New callers pass `"ket_dan_to_nguyen_anh"` or `"nguyen_anh_to_hoa_than"` -> evaluates against that step's exact `targets` block.

---

### 1.2 Multi-Step `StatSheet` Stacking Verification (`ket_dan_to_nguyen_anh` + `nguyen_anh_to_hoa_than`)

**Full Lifecycle Audit (already verified in source):**
1. **Persistence on `Character` (`src/gameplay/character/character.gd:232, 423, 642-643, 1351-1365, 1562`):**
   - `player.tribulation_buffs` is an `Array` of Dictionaries.
   - `_clean_mod_container_list()` (`character.gd:1351-1365`) deep-duplicates every Dictionary in `tribulation_buffs` (preserving `step_id`, `source`, `label`, `budget_w`, etc.) and normalizes `mods` into `[{"stat": String, "value": float}]`. Save/load roundtrips both steps losslessly!
2. **Step-Keyed Deduplication (`src/gameplay/session/game_session.gd:6631-6641`):**
   - `_run_tribulation()` stamps `tb["step_id"] = str(tk.get("step_id", ""))` and deduplicates strictly by `step_id`.
   - Clearing `ket_dan_to_nguyen_anh` appends entry 0 (`step_id == "ket_dan_to_nguyen_anh"`); later clearing `nguyen_anh_to_hoa_than` appends entry 1 (`step_id == "nguyen_anh_to_hoa_than"`). Neither overwrites the other.
3. **Additive Aggregation in `StatSheet` (`src/gameplay/character/stat_sheet.gd:558-559, 1062-1073, 1140-1170`):**
   - Phase 4 runs `if not c.tribulation_buffs.is_empty(): sheet._add_tribulation_mods(c)` in **ALL THREE** sheet build modes (`_MODE_FULL`, `_MODE_NUMERIC`, `_MODE_COMBAT_PRE_ITEM`).
   - `_add_tribulation_mods()` iterates every row in `c.tribulation_buffs` and calls `add_mod(src, st, val, KIND_TRIBULATION)` for every mod.
   - In `_MODE_FULL`, `_mods[stat]` appends both entries separately; `total(stat)` sums both integer-quantized values cleanly (`+18 + +30 = +48`).
   - In `_MODE_NUMERIC` & `_MODE_COMBAT_PRE_ITEM`, `add_mod_num` adds both quantized integers to `_num_sums[stat]` and `_num_sums_no_item[stat]` cleanly, preserving exact numeric parity with `_MODE_FULL`.
   - Verified downstream consumers (`build_generator.gd:796,804,1132,1273`, `rating_service.gd:1319`, `market_eval.gd:375,2203`, `fighter_compiler.gd:955`): all treat `tribulation_buffs` as a variable-length `Array` — zero single-entry assumptions.
4. **Canonical `tempered_buff.source` Naming Contract (REQUIRED for `PACK_SCHEMA.md` & `CANON_HOOKS.md`):**
   - **Step 2 (`nguyen_anh_to_hoa_than`) MUST keep `"source": "tribulation_tempered"`** — `tribulation_run_test.gd:273-278`, `tribulation_ui_test.gd:305,373,399`, and `design/gdd/thien-kiep.md` Rule 9 explicitly assert `source == "tribulation_tempered"`.
   - **Step 1 (`ket_dan_to_nguyen_anh`) MUST use `"source": "tribulation_tempered_na"`**:
     - Distinct `source` key so `StatSheet.explain(stat)` shows two clearly separated Breakdown lines (`tribulation_tempered_na` and `tribulation_tempered`) instead of two duplicate `"tribulation_tempered"` rows.
     - Starts with `"tribulation_tempered"`, so legacy fallback substring scan `s.contains("tribulation_tempered")` in `character_window.gd:2176` automatically recognizes both!
   - **UI polish in `character_window.gd:2189-2229, 4921-4939`:**
     - `_build_tribulation_buff_badge()` already loops over all buffs in `_tribulation_buffs_of(v)` and renders one `✦` line per step — upgrade it to resolve each buff's localized label via `_loc().resolve_optional_data("tribulation_rules", step_id, "tempered_buff_label")` so live locale switching updates CharacterWindow badges too.
     - In the Fate tab (`character_window.gd:4921-4938`), assign `r_tk.name = "FateTribulationBuff"` for index `0` and `"FateTribulationBuff_%d" % idx` for index `>= 1` so Godot never auto-mangles node names when 2 buffs are held, while preserving `_find(w, "FateTribulationBuff")` in `tribulation_ui_test.gd:433`.

---

### 1.3 `_create_tribulation_reward_item()` Complete 7-Kind Audit (`src/gameplay/session/game_session.gd:8741-8769`)

Every reward kind permitted by `items_rarity.json:kind_offset` and `TribulationRules._template_exists()` was audited against `ItemFactory` (`src/gameplay/items/item_factory.gd`):

| Kind | Current `game_session.gd` Code | Bugs / Risks Found | Required Wave 3 Fix |
|---|---|---|---|
| `"material"` | `items.material(tpl, qty)` | If `tpl` is unknown, `items.material()` fabricates a dummy `{value: 1}` record instead of `{}`. | Guard `if gd.material(tpl).is_empty(): return {}`; otherwise `return items.material(tpl, qty)`. Stackable (`qty >= 1`). |
| `"treasure"` | `items.treasure(tpl)` + `if qty > 1: tr["qty"] = qty` | (1) No unknown-template guard. (2) Treasures are **non-stackable** (`ItemFactory.is_stackable == false`); setting `qty > 1` on a non-stackable `max_uses` treasure violates inventory stacking invariants. (3) Drops optional `way_id` for `dao_slip`. | Guard `if gd.treasure(tpl).is_empty(): return {}`. Build `opts := {}`; forward `way_id` if present. Keep `qty: 1` for all treasure rewards (validator enforces `qty == 1` on non-stackable kinds). |
| `"talisman"` | `items.talisman(tpl, qty)` | **HIGH-IMPACT BUG:** Passes default `tier = -1`. Fixed-tier talismans (`pha_canh`) resolve to `fixed_tier`, **but scaled-tier talismans (`loi_phu`, `kim_giap_phu`, `suc_dia`, etc.) silently default to Tier 0 (Qi Refining)!** Also lacks unknown-template guard. | Guard `if Talismans.def_of(gd, tpl).is_empty(): return {}`. Compute `var tal_tier: int = int(choice.get("tier", player.realm_index))` (note: `player.realm_index` has already advanced to `to_realm` at claim time, e.g., `3` for NA / `4` for HT; `Talismans.resolve_tier()` automatically overrides with `fixed_tier` for fixed talismans and clamps scaled talismans to `0..max_realm`). Return `items.talisman(tpl, qty, tal_tier)`. |
| `"pill"` | `items.pill(tpl, int(choice.get("quality", 1)), qty)` | No unknown-recipe guard (`items.pill` fabricates a dummy pill if recipe missing). Default `quality = 1` (Trung phẩm) is fine, and `choice.quality` (`0..3`) is respected. | Guard `if gd.recipe(tpl).is_empty(): return {}`. Return `items.pill(tpl, clampi(int(choice.get("quality", 1)), 0, 3), qty)`. |
| `"herb"` | `items.herb(tpl, float(choice.get("age", 10.0)))` | (1) No unknown-herb guard. (2) Default `age = 10.0` produces a tiny immature sprout for R4–R5 herbs whose `mature_years` is `100..500`! (3) Herbs are non-stackable (`items.herb` has no `qty`). | Guard `var hdef: Dictionary = gd.herb(tpl); if hdef.is_empty(): return {}`. Default age to `float(choice.get("age", float(hdef.get("mature_years", 10.0))))`. Enforce `qty == 1` for non-stackable herbs (or loop `claim_tribulation_reward` if `qty > 1`). |
| `"artifact"` | Checks `named_item(tpl)` -> `items.named_artifact(tpl, player.realm_index, db, year)`; else `items.artifact(rng, player.realm_index, int(choice.get("grade", 3)), "", tpl)` | **CRITICAL FALLBACK BUG:** (1) If `tpl` is a unique `named_item` already owned in the world, `named_artifact()` returns `{}`, falling through to `items.artifact(..., "", tpl)` where `tpl` is NOT an artifact base ID — causing `items.artifact` to roll a completely random base! (2) Ignores optional `choice.tier` and `choice.element`. (3) No guard if `tpl` is neither a valid `named_item` nor a valid `artifact_base`. | Compute `var art_tier: int = clampi(int(choice.get("tier", player.realm_index)), 0, maxi(0, gd.realms().size() - 1))`. If `not gd.named_item(tpl).is_empty()`: call `items.named_artifact(tpl, art_tier, db, year)`; if empty (unique collision), fall back cleanly to `var nt := gd.named_item(tpl); return items.artifact(rng, art_tier, int(nt.get("grade", choice.get("grade", 3))), str(nt.get("element", "")), str(nt.get("base", "")))` (preserves base, grade, and element!). Else if `not gd.artifact_base(tpl).is_empty()`: return `items.artifact(rng, art_tier, int(choice.get("grade", 3)), str(choice.get("element", "")), tpl)`. Else `return {}`. *(Recommendation to `@tk-lore-advisor`: prefer repeatable named artifacts or artifact bases over world-uniques.)* |
| `"cong_phap"` | Scans `items_cong_phap.templates` for `cp.id == tpl`, else falls back to `items.cong_phap(rng, 2)` | (1) `TribulationRules._template_exists()` looked at wrong key `"techniques"` (see §1.1). (2) Unknown `tpl` silently rolled a random Tier 2 manual instead of returning `{}` (masking typos!). | Scan `gd.file("items_cong_phap").get("templates", [])` matching `str(cp.get("id", "")) == tpl or str(cp.get("tech_id", "")) == tpl` -> `return items.manual_from_template(cp)`. Return `{}` when `tpl` is unknown. |

**Recommendation for `PACK_SCHEMA.md` §4.3 (Optional Reward Keys):**
Permit optional `"tier"` (`int`, `0..4`, for `talisman` / `artifact`), `"element"` (`string`, for rolled `artifact`), and `"way_id"` (`string`, for `dao_slip` `treasure`) alongside existing optional `"quality"` (`pill`), `"age"` (`herb`), and `"grade"` (`artifact`).

---

### 1.4 Breakthrough Roll & `cultivation_realms.json` Alignment Check

Audited `src/gameplay/cultivation/cultivation_rules.gd:215-288` and `assets/data/cultivation_realms.json:137-186`:
- **`ket_dan` -> `nguyen_anh` (Step 1, `realm_index == 2`):** `item_tag: "hoa_anh_dan"`, `base_chance: 0.0037`, `pill_chance: 0.02`, `condition: {"type": "tam_ma_max", "value": 20}`, `gate_factor: 0.32`.
- **`nguyen_anh` -> `hoa_than` (Step 2, `realm_index == 3`):** `item_tag: "hoa_than_dan"`, `base_chance: 0.003`, `pill_chance: 0.0225`, `condition: {"type": "insight", "consumed": false}`, `gate_factor: 0.2`.
- **Handoff hook (`game_session.gd:6312-6316, 6343-6345`):** Already 100% data-driven! `TribulationRules.step_for(gd, player.realm_index)` and `TribulationRules.should_trigger(gd, player.realm_index, tribulation_enabled)` automatically trigger `ket_dan_to_nguyen_anh` at `realm_index == 2` the instant that step row is added to `tribulation_rules.json` — zero `cultivation_rules.gd` code changes required!
- **HARD WARNING FOR `@tk-lore-advisor` & `@tk-build-smith` (Do NOT change `cultivation_realms.json` `gate_factor`/`pill_chance`/`base_chance` casually):**
  Four non-tribulation unit tests hardcode `nguyen_anh`'s exact current numbers (`pill_chance = 0.02`, `base_chance = 0.0037`, `gate_factor = 0.32`):
  1. `tests/unit/character/stat_keys_test.gd:40` — `var pills: Array = [0.04, 0.045, 0.02, 0.0225]`
  2. `tests/unit/cultivation/cultivation_rules_test.gd:368` — asserts `(... ) * 0.32`
  3. `tests/unit/cultivation/progression_edges_stat_sheet_test.gd:273` — asserts `0.2725 * 0.32 = 0.0872`
  4. `tests/unit/session/breakthrough_flow_test.gd:295` — asserts `"0.118%"` (`0.0037 * 0.32`)
  - Keeping `cultivation_realms.json` unchanged and calibrating Step 1 (`ket_dan_to_nguyen_anh`) to `p_t_edge ≈ 0.93 ± 0.03` yields an effective edge crossing rate of `~0.30 × 0.93 ≈ 0.28`, staying right on target with **zero** churn to cultivation tests.

---

## 2. L10n Architecture & `TribulationScreen` UI Plan (ADR-0005 / ADR-0006 / ADR-0010)

### 2.1 Tier-2 Sidecar Overlay Schema (`assets/data/l10n/{vi,en}/`)

Strictly follows `Loc` (`src/ui/l10n/loc.gd:266-304, 662-703`), `tools/l10n/lint_strings.py`, `tools/l10n/lint_glossary.py`, and `tools/l10n/run_l10n_ci.py`:
- **Overlay Location:** Strictly under `assets/data/l10n/{vi,en}/` (NEVER at top-level `assets/data/*.json`, preserving `data_bin_l10n_bytes == 0`).
- **Base JSON Convention (`assets/data/tribulation_rules.json` & `assets/data/tribulation_bosses.json`):**
  - Base JSON carries clean single-language fallback strings (`name` = `name_vi`, `lore` = `lore_vi`, `tactical_note` = `tactical_note_vi`, `reward.label` = `reward.label_vi`, `tempered_buff.label` = `tempered_buff.label_vi`) — NO `_vi`/`_en` keys in base JSON, NO parenthetical `"VI (EN)"` mashups (retires legacy `"Kim Lôi Tôn (Golden Thunder Sovereign)"` per `localization.md` Rule 3 & `RUBRIC_PROSE.md`).
- **Four Tier-2 Sidecar Overlay Files (exact schema matching `PACK_SCHEMA.md` §5):**

1. **`assets/data/l10n/{vi,en}/tribulation_rules.json`** (`domain: "tribulation_rules"`):
   ```json
   {
     "schema_version": 1,
     "locale": "en",
     "domain": "tribulation_rules",
     "records": {
       "ket_dan_to_nguyen_anh": {
         "name": "Minor Nascent-Soul Tribulation",
         "lore": "...",
         "tempered_buff_label": "Nascent-Tribulation Tempered"
       },
       "nguyen_anh_to_hoa_than": {
         "name": "Grand Deity-Transformation Tribulation",
         "lore": "...",
         "tempered_buff_label": "Heavenly-Tribulation Tempered"
       }
     }
   }
   ```
2. **`assets/data/l10n/{vi,en}/tribulation_bosses.json`** (`domain: "tribulation_bosses"`):
   ```json
   {
     "schema_version": 1,
     "locale": "en",
     "domain": "tribulation_bosses",
     "records": {
       "<boss_id>": {
         "name": "...",
         "lore": "...",
         "tactical_note": "...",
         "reward_label": "..."
       }
     }
   }
   ```

**CI Gate Integration (`tools/l10n/lint_strings.py`, `lint_glossary.py`, `run_l10n_ci.py`, `font_check.gd`):**
- `lint_glossary.py:570-590` automatically scans ALL `assets/data/l10n/**/*.json` for `schema_version >= 1` and C1–C10 (`K_collision == 0`).
- `font_check.gd` automatically scans ALL `assets/data/l10n/**/*.json` and `assets/l10n/ui/*.po` for non-ASCII glyph coverage (`G_tofu == 0`, 146/146 VI letters, zero bbox clips).
- In Wave 3 (AFTER `@tk-merger` lands the 4 overlay files), add `tribulation_rules` (`tribulation_steps[].id`) and `tribulation_bosses` (`bosses[].id`) to `tools/l10n/lint_strings.py:_expected_p0_record_ids()` so `run_l10n_ci.py` permanently enforces `C_data_P0(vi/en) == 1.0000` + zero printf specifiers (`OVERLAY_PRINTF_SPEC`) on every tribulation step and boss!

### 2.2 Clean ADR-0006 L10n Data Flow (`GameSession` -> `GameQuery` -> `TribulationScreen`)

Strict layer separation (verified against `ui_frontend_rule_test.gd`):
1. **`src/gameplay/` NEVER imports `Loc` (ADR-0006 Decision 4):**
   - `GameSession.tribulation_preview()` (`game_session.gd:6407-6477`) enriches its pure data snapshot with the new non-breaking base fields:
     - Top-level: `"step_name": str(step.get("name", ""))`, `"step_lore": str(step.get("lore", ""))`, `"tempered_buff_w": TribulationRules.step_tempered_buff_w(cfg, step)`
     - Per boss in `pool`: `"lore": str(b.get("lore", ""))`, `"tactical_note": str(b.get("tactical_note", ""))`, `"effects": Array(b.get("build", {}).get("effects", [])).duplicate()`
   - `TribulationRunner.run()` stamps `"boss_id"` onto every entry of `reward_choices`, `"tempered_buff_w"` onto the result, and `"budget_w"` onto `tempered_buff`.
2. **`GameQuery` (`src/gameplay/session/game_query.gd:4318-4330`) optional overlay resolution:**
   - Add an optional `loc: Variant = null` parameter (defaulting to `null`, preserving 100% signature compatibility) to `tribulation_preview(s, loc = null)` and `tribulation_result(s, loc = null)`.
   - When `_active_l10n_provider(loc)` is available (same `Engine.get_meta(&"_game_query_l10n_provider")` pattern already used at `game_query.gd:647-685`), resolve non-empty overlay strings via `provider.call(&"resolve_optional_data", ...)` for:
     - `tribulation_rules`: `step_id` -> `name`, `lore`, `tempered_buff_label`
     - `tribulation_bosses`: `boss_id` -> `name`, `lore`, `tactical_note`, `reward_label`
   - Never emits `[MISSING:...]` sentinels for synthetic test IDs (uses `resolve_optional_data`, falling back to base snapshot strings).
3. **`TribulationScreen` (`src/ui/windows/tribulation_screen.gd`) live locale resolution (`refresh_locale()`):**
   - Because `TribulationScreen.refresh_locale()` (`tribulation_screen.gd:155-161`) re-renders from the cached `view` Dictionary on live VI ↔ EN ↔ `en_PSEUDO` switch (tested by `ui_l10n_ime_refresh_test.gd`), `TribulationScreen` resolves Tier-2 overlays **live** via a small private helper `_l10n_opt(domain: String, rec_id: String, field: String, fallback: String) -> String`:
     ```gdscript
     func _l10n_opt(domain: String, rec_id: String, field: String, fallback: String) -> String:
         var l: Loc = _loc()
         if l != null and rec_id != "":
             var hit: String = l.resolve_optional_data(domain, rec_id, field)
             if not hit.is_empty():
                 return hit
         return fallback
     ```
   - This exact pattern mirrors `abode_screen.gd:642-645`!
   - Live-resolved surfaces in `TribulationScreen`:
     - **Step title & flavor:** `_l10n_opt("tribulation_rules", step_id, "name", prev.get("step_name", ""))` & `"lore"`
     - **Boss pool cards (`_boss_pool_card`):** `"name"`, `"lore"`, `"tactical_note"`, `"reward_label"` (keyed by `b.id`)
     - **Wave cards (`_wave_card`) & replay payload:** boss `"name"` (keyed by `w.boss_id`)
     - **Failure summary (`_build_failure_outcome`):** fatal boss `"name"` (keyed by `fb.id`)
     - **Survival tempered buff panel (`_build_survival_outcome`):** `"tempered_buff_label"` (keyed by `step_id`) + dynamic `budget_w` (integer-formatted `int(roundf(budget_w))`, defaulting to `60` for legacy snapshots)
     - **Reward choice cards (`_reward_choice_card`):** `"reward_label"` (keyed by `ch.boss_id` when present, else fallback `ch.label`)
   - **Zero `en_PSEUDO` double-wrapping:** Because `Loc.resolve_optional_data` applies `pseudo_transform` once directly from the JSON sidecar, resolving directly from `_loc()` inside `TribulationScreen` guarantees clean `««...»»` pseudo-localization on live switches without mutating `view`!

### 2.3 `TribulationScreen` UI Improvements & New `.po` Keys (1280×720 Compact & Widescreen)

All UI enhancements strictly follow **ADR-0005** (`TooltipLayer.set_tip` only, zero `tooltip_text`), **ADR-0006** (read-only `view` snapshot, zero `GameSession` access), **ADR-0010** (`_t(...)` with `{token}` placeholders, zero `tr()`, zero printf specifiers, zero hardcoded `locale == "vi"` branches), and **Accessibility** (`accessibility_name != ""` on every `Button` and focusable card):

1. **Confirmation Header (`_build_confirmation`):**
   - Display localized **Step Title** when available (e.g., `Minor Nascent-Soul Tribulation — 2 Waves` / `Tiểu Thiên Kiếp Nguyên Anh — 2 Đợt`), falling back to existing `ui.trib.heavenly_tribulation_thien_kiep_waves` when `step_id` has no overlay (preserves legacy fixtures).
   - Display localized **Step Realm Transition** using `_loc().fmt` / `cultivation_realms` overlay (instead of raw `from_realm.replace("_", " ").capitalize()` which printed `"Nguyen Anh → Hoa Than"` without diacritics!).
   - Render a subtle italic **Step Lore** line (`step_lore`) beneath the warning banner (or inside the top header block) with `AUTOWRAP_WORD_SMART` and muted ink color (`Color(Illustrated.INK, 0.85)`).
2. **Boss Pool Cards (`_boss_pool_card`, 3 columns widescreen / 1 column compact at `1280×720`):**
   - **Header row:** Localized Boss `name` (`HeadingLabel`) + Draw Weight pill (`BossWeight_<id>`). *(Remove `[provisional]` suffix automatically since all 15 bosses set `provisional: false`.)*
   - **Threat & Scaling row:** Localized `main_kind` threat label (`body` / `qi` / `soul`) + `pool ×1.XX · Off N · eHP M`.
   - **Offence Shares row:** `Body X% · Qi Y% · Soul Z%`.
   - **Tactical Counterplay Note (NEW visible 1-line cue):** Render localized `tactical_note` in a crisp wrapped line (`Color("#5C4018")` warm bronze ink, 12px/13px) so the player immediately sees what counters this boss *before* committing!
   - **Arts & Resists:** Render localized art display names (looking up `_l10n_opt("combat_library", aid, "name", aid)` when available, keeping art count) + formatted resist tags (`phys +25, lightning +40`).
   - **Defeat Reward Offer:** Localized `reward_label` in `Illustrated.GILT`.
   - **Rich `TooltipLayer.set_tip(card, ...)` (ADR-0005):**
     - `title`: localized Boss `name`
     - `fact`: `"<Threat> · Weight <w> (<share>)"`
     - `summary`: localized Boss `lore` (1–2 sentences of atmospheric xianxia lore, falling back to `ui.trib.part_of_the_step_s_visible_boss_pool_may_app` when empty!)
     - `lines`: tactical note, draw weight, base pool mult, Off/eHP estimates, arts list, resistances, effects (if non-empty), defeat reward offer.
   - **Zero clipping at `1280×720`:** Keep `lore` strictly inside the card tooltip (keeping the 3-column boss grid height clean & scannable for 6 and 9 bosses without excessive scrolling!), while surfacing the crisp 1-line `tactical_note` directly on each card!
3. **Survival Outcome (`_build_survival_outcome`):**
   - Replace hardcoded `60 W` (`tribulation_screen.gd:820, 842`) with dynamic `var budget_w: int = int(roundf(float(buff.get("budget_w", v.get("tempered_buff_w", 60.0)))))` using new `.po` key `ui.trib.lasting_buff_w`:
     - EN: `"Lasting Buff: {p0} [{p1} · {p2} W]"`
     - VI: `"Hiệu quả vĩnh viễn: {p0} [{p1} · {p2} W]"`
   - Tooltip `fact` uses new `.po` key `ui.trib.buff_budget_fact`:
     - EN: `"{p0} ({p1} W budget)"`
     - VI: `"{p0} (ngân sách {p1} W)"`
   - Note: For Step 2 (`budget_w == 60`) and legacy test fixtures omitting `budget_w` (defaults to `60`), EN renders `"Lasting Buff: ... [tribulation_tempered · 60 W]"` — 100% matching `tribulation_ui_test.gd:305`!
   - Keep `ui.trib.lasting_buff_60_w` in `en.po` / `vi.po` (or verify nothing else calls it) so `C_ui(vi/en) == 1.0000` with zero missing keys.
4. **New Tier-1 `.po` Keys Required in BOTH `assets/l10n/ui/en.po` & `assets/l10n/ui/vi.po`:**
   - `ui.trib.step_header_waves`: EN `"{p0} — {p1} Waves"` / VI `"{p0} — {p1} Đợt"`
   - `ui.trib.tactical_cue`: EN `"Counter: {p0}"` / VI `"Khắc chế: {p0}"`
   - `ui.trib.lasting_buff_w`: EN `"Lasting Buff: {p0} [{p1} · {p2} W]"` / VI `"Hiệu quả vĩnh viễn: {p0} [{p1} · {p2} W]"`
   - `ui.trib.buff_budget_fact`: EN `"{p0} ({p1} W budget)"` / VI `"{p0} (ngân sách {p1} W)"`
   - `ui.trib.effects`: EN `"Effects: {p0}"` / VI `"Hiệu ứng: {p0}"`
   - *(All keys strictly use named `{p0}`..`{p2}` tokens — zero printf `%s`/`%d`, zero C1–C10 collisions, zero broken Wiki links.)*
5. **`map_screen.gd` Fixtures (`src/ui/greybox/map_screen.gd:6599-6720`):**
   - Update `_tribulation_confirm_fixture()` to include `step_name`, `step_lore`, `lore`, `tactical_note` on bosses so `map_shot_harness.gd` screenshots show the full Act XI polish (and support an optional `step_id` param so we can screenshot both `ket_dan_to_nguyen_anh` and `nguyen_anh_to_hoa_than` in Wave 4 visual verification!).
   - `_tribulation_result_fixture()` already reads dynamically from `TribulationRules.bosses_for_step(gd, "nguyen_anh_to_hoa_than")` (just ensure index picks cover 1 `body`, 1 `qi`, 1 `soul` boss out of the 9-boss pool!).
6. **`TerminalViews` (`src/debug_terminal/terminal_views.gd:1900-2181`):**
   - Surface optional `step_name`, boss `tactical_note`, and dynamic `budget_w` cleanly without breaking any existing `tribulation_ui_test.gd` terminal assertions (`Waves: 3`, `Kim Lôi Tôn`, `LASTING BUFF`, `tribulation_tempered`, `1) ...`).

---

## 3. Existing Tests Impact List & Wave 3 Update Plan

Every file in `tests/` referencing tribulation rules, steps, bosses, or `ket_dan` breakthroughs was audited (`Select-String` across the entire `tests/` tree).

### 3.1 Tests Requiring Updates (Will Break Once 2 Steps / 15 Bosses Land)

| # | Test File & Exact Lines | Hardcoded Assumption | Wave 3 Update Plan (Preserving 100% of AC-TK-* Invariants) |
|---|---|---|---|
| 1 | `tests/unit/tribulation/tribulation_handoff_test.gd:51-58` | `for realm_idx in [0, 1, 2]: assert_false(TribulationRules.should_trigger(gd, realm_idx))` and uses realm `2` (`ket_dan`) as an "unlisted step". | Update unlisted realm loop to `[0, 1]` (Qi Refining -> Foundation Establishment, Foundation Establishment -> Core Formation) and test unlisted immediate advancement at `realm_idx = 1` (`truc_co -> ket_dan`). **Add** explicit `AC-TK-01` assertions verifying BOTH `realm_idx = 2` (`ket_dan_to_nguyen_anh`, 2 waves) and `realm_idx = 3` (`nguyen_anh_to_hoa_than`, 3 waves) trigger and defer realm entry! |
| 2 | `tests/unit/tribulation/tribulation_lint_test.gd:40-48, 56-216` | (a) `_fx_pool()` only defines bosses for `["nguyen_anh_to_hoa_than"]` — when `tribulation_rules.json` adds `ket_dan_to_nguyen_anh`, every `TribulationRules.lint(gd, {}, _fx_pool())` call fails coverage on `ket_dan_to_nguyen_anh`! (b) Lines 211–216 index `step_ok[0]` assuming index `0` is the 60 W `nguyen_anh_to_hoa_than` step! | (a) Add a helper `_rules_single_step(gd, "nguyen_anh_to_hoa_than")` (or pass `_fx_pool_all_steps()` covering both steps) so every `AC-TK-68..79` boundary test keeps testing exact single-step boundaries cleanly without false failures on the sibling step. (b) Look up `nguyen_anh_to_hoa_than` by `id` instead of `[0]`. (c) **Add new unit tests** for per-step `baseline_ref`, `pool_ramp`, `bm_max`, `tempered_buff_w`, `ket_dan_to_nguyen_anh` 2-wave lint bounds, and `cong_phap` `_template_exists()` fix! |
| 3 | `tests/integration/tribulation/tribulation_run_test.gd:349` | `assert_eq(Array(pv.pool).size(), 6, "all 6 starter pool bosses shown with weights")` | Update to `assert_eq(Array(pv.pool).size(), 9, "all 9 Deity-Transformation pool bosses shown with weights")` AND **add** a full end-to-end integration test covering: (1) clearing `ket_dan_to_nguyen_anh` (2 waves, `tribulation_tempered_na`), (2) then clearing `nguyen_anh_to_hoa_than` (3 waves, `tribulation_tempered`), (3) verifying BOTH buffs stack additively in `StatSheet` (`build`, `build_numeric`, `build_combat`) and survive save/reload, and (4) verifying `_create_tribulation_reward_item()` materializes every reward of all 15 live bosses cleanly! |
| 4 | `tests/integration/tribulation/tribulation_combat_test.gd:173-209` | `test_harness_measure_accuracy_and_breakdowns_ac65` runs `TribulationHarness.measure()` on the live `nguyen_anh_to_hoa_than` pool assuming 6 bosses with weights `[2, 1, 2, 1, 2, 1]` and hardcoded boss ID `"tk_tam_ma_loi_anh"` (`p_t_hat == 0.37381`). | Pass an explicit 6-boss `[2, 1, 2, 1, 2, 1]` fixture pool via `opts: {"pool": ...}` (just like `tribulation_formulas_test.gd:135` already does!) so `AC-TK-65`'s exact analytical `0.37381` mathematical check stays rock-solid independent of live pool growth, AND **add** a live-pool test measuring both `ket_dan_to_nguyen_anh` (6 bosses, 2 waves) and `nguyen_anh_to_hoa_than` (9 bosses, 3 waves) with `TribulationHarness.evaluate_targets(..., step_id)`! |
| 5 | `tests/unit/tribulation/tribulation_ui_test.gd:466-478` | Line 469 checks `pool.size() >= 6` (still passes for 9!). **HOWEVER**, line 473 checks `_find(sc, "BossCard_tk_kim_loi_ton") != null` and line 478 checks `"\n".join(t_lines).contains("Kim Lôi Tôn")` against live `GameQuery.tribulation_preview(s)`! | **Coordination note to `@tk-xianxia-expert` & `@tk-build-smith`:** If `tk_kim_loi_ton` (Kim Lôi Tôn) is elevated/kept among the 9 Step 2 bosses, lines 473 & 478 keep passing automatically! If its ID or name changes, update lines 473 & 478 to assert against the live first boss ID/name (plus verify `pool.size() == 9` for Step 2 and `pool.size() == 6` for Step 1). Also **add** UI tests for: Step 1 (2 waves + dynamic `budget_w`), boss `tactical_note` rendering, boss `lore` inside `TooltipLayer.set_tip`, live VI ↔ EN ↔ `en_PSEUDO` `refresh_locale()`, and zero `tooltip_text`! |
| 6 | `tests/integration/tribulation/tribulation_run_test.gd:273-274` | Asserts `attack_pct +30` and `defense_pct +30` from `"tribulation_tempered"` on Step 2 survival. | **Coordination note to `@tk-lore-advisor`:** If Step 2's `tempered_buff.mods` changes from `{attack_pct: 30, defense_pct: 30}` (e.g. to `{attack_pct: 20, defense_pct: 20, resist_pct: 16}`), update lines 273–274 to assert dynamically against `TribulationRules.step_by_id(gd, "nguyen_anh_to_hoa_than").tempered_buff.mods` (keeping `source == "tribulation_tempered"` and total W `<= 60.0`!). |

### 3.2 Audited Tests Confirmed SAFE (Zero Breakage Expected)

| Test File | Why Safe |
|---|---|
| `tests/unit/tribulation/tribulation_draw_test.gd` | Uses local `_fx_pool()` for all `AC-TK-13..21` tests. |
| `tests/unit/tribulation/tribulation_carryover_test.gd` | Uses local `_fx_pool()` for all `AC-TK-25..32` tests. |
| `tests/unit/tribulation/tribulation_endings_test.gd` | Uses local `_fx_pool()` for all `AC-TK-38..43` tests. |
| `tests/unit/tribulation/tribulation_formulas_test.gd` | Uses local `_fx_pool()` and explicit `rules_override` for all `AC-TK-58..66` tests (guaranteed safe by `rules_override > step` precedence!). |
| `tests/unit/tribulation/tribulation_runner_test.gd` | Lines 55–114 use local `_fx_pool()`; lines 117–149 run real Combat determinism (`AC-TK-09`) on live `nguyen_anh_to_hoa_than` pool — will automatically exercise the new 9-boss Step 2 pool! (Add a Step 1 determinism check too in Wave 3.) |
| `tests/integration/beasts/succession_and_save_roundtrip_test.gd:484-550` | Reads `steps[0]`, derives `from_realm`/`to_realm` dynamically, and uses injected `loss_fight`/`win_fight` stubs. Works cleanly for either step (2 or 3 waves — single post-run F6 pass is wave-count-independent!). |
| `tests/integration/crafting/talisman_tribulation_and_economy_test.gd` | Explicitly tests `realm_index = 3` (`nguyen_anh_to_hoa_than`) with injected stubs. |
| `tests/integration/meta/achievements_milestones_integration_test.gd:498-515` | Explicitly calls `TribulationRules.step_for(s_tk.gd, 3)` (`nguyen_anh_to_hoa_than`). |
| `tests/unit/combat/combat_dao_bugfixes_test.gd:293-345` | Explicitly calls `TribulationRules.step_for(gd, 3)`. |
| `tests/unit/combat/fight_meter_writeback_test.gd:135-185` | Explicitly tests `realm_index = 3` with injected stub. |
| `tests/integration/crafting/talisman_utilities_integration_test.gd`, `progression_edges_perk_pick_test.gd`, `progression_edges_stat_sheet_test.gd`, `progression_edges_test.gd` | Set `tribulation_enabled = false` or test `realm_index = 0..1`. |
| `tests/unit/session/breakthrough_flow_test.gd:287-308` | Calls `breakthrough()` at `realm_index = 2` with `tam_ma = 30.0 > 20` (refused / returns `needs_confirm: true` before any roll). Safe **as long as `cultivation_realms.json` `nguyen_anh.entry_requirement` is unchanged** (§1.4). |
| `tests/integration/ui/ui_frontend_rule_test.gd`, `ui_no_builtin_tooltips_test.gd`, `tests/integration/l10n/ui_l10n_ime_refresh_test.gd` | Verified compliant with §2.2–§2.3 design (zero `GameSession` bypass, zero `tooltip_text`, full `refresh_locale()` support). |

---

## 4. Wave 3 Execution Checklist (Owned by `@tk-engine` after Wave 2 Packs & Merge)

1. Implement §1.1–§1.3 upgrades in:
   - `src/gameplay/tribulation/tribulation_rules.gd`
   - `src/gameplay/tribulation/tribulation_runner.gd`
   - `src/gameplay/tribulation/tribulation_harness.gd`
   - `src/gameplay/session/game_session.gd` (`tribulation_preview`, `_create_tribulation_reward_item`)
   - `src/gameplay/session/game_query.gd` (`tribulation_preview`, `tribulation_result`)
2. Implement §2.2–§2.3 L10n & UI upgrades in:
   - `src/ui/windows/tribulation_screen.gd`
   - `src/ui/windows/character_window.gd`
   - `src/ui/greybox/map_screen.gd` (`_tribulation_confirm_fixture`, `_tribulation_result_fixture`)
   - `src/debug_terminal/terminal_views.gd`
   - `assets/l10n/ui/en.po` & `assets/l10n/ui/vi.po` (new `ui.trib.*` keys)
   - `tools/l10n/lint_strings.py` (register `tribulation_rules` & `tribulation_bosses` in `_expected_p0_record_ids()`)
3. Update & expand test suites per §3.1 (zero weakened `AC-TK-*` assertions; add multi-step stacking, all-15-boss reward materialization, per-step lint/harness, and live VI/EN `TribulationScreen` tests).
4. Run full verification in coordination with `@coordinator` (zero concurrent Godot processes):
   - `python -I tools/l10n/run_l10n_ci.py` -> `0` violations
   - `python -I tools/run-tests-balanced.py ... --jobs 8` -> 100% PASS (`tribulation`, `ui_frontend_rule`, `ui_no_builtin_tooltips`, `ui_l10n_ime_refresh`, `breakthrough_flow`, `succession_and_save_roundtrip`, `talisman_tribulation_and_economy`)
   - Retained `1280×720` Run & Observe screenshots of `TribulationScreen` (Step 1 + Step 2, VI + EN, confirm + result + hovered boss tooltip) visually inspected via `read_file`.
