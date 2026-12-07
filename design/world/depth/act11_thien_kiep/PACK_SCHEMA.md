# Act XI: Heavenly Tribulation (Thiên Kiếp) — Staging Pack Schema (`PACK_SCHEMA.md`)

- **Authority:** `@tk-merger` (Single Writer, Schema/Validator Author & QA Gatekeeper)
- **Coordinates With:** `ENGINE_SPEC.md` (`@tk-engine`), `BUILD_SPEC.md` (`@tk-build-smith`), `RUBRIC_TRIBULATION.md` (`@tk-critic-builds`), `RUBRIC_PROSE.md` (`@tk-critic-prose`), `XIANXIA_GUIDE.md` (`@tk-xianxia-expert`), `CANON_HOOKS.md` (`@tk-lore-advisor`)
- **Validator (built once `ENGINE_SPEC.md` + `RUBRIC_PROSE.md` land):**
  `python -I tools/design/world/check_act11_tribulation.py <pack.json ...>` / `--all` / `--json` / `--self-test`
- **Hard Guardrails:** Never commit; never touch `assets/data/l10n/zh_CN/`; never touch `site/data/*.data.js`; never run concurrent Godot processes.

---

## 1. Disjoint Staging Packs & Wave 2 Ownership

Wave 2 authors write **exclusively** to the two disjoint staging JSON packs under `design/world/depth/act11_thien_kiep/`. Authors NEVER edit `assets/data/`, `assets/data/l10n/`, `src/`, or `tests/` directly; `@tk-merger` is the sole writer for live data & L10n overlays in Wave 3.

| Staging Pack File | `pack_id` | Step ID (`step.id`) | Realm Transition | Waves | Boss Count | `main_kind` Split (`body/qi/soul`) |
|---|---|---|---|---:|---:|---|
| `design/world/depth/act11_thien_kiep/pack_step1_na_bosses.json` | `pack_step1_na_bosses` | `ket_dan_to_nguyen_anh` | `ket_dan` -> `nguyen_anh` (R2 -> R3) | **2** | **6** | **2 / 2 / 2** (`33.3%` weight each) |
| `design/world/depth/act11_thien_kiep/pack_step2_ht_bosses.json` | `pack_step2_ht_bosses` | `nguyen_anh_to_hoa_than` | `nguyen_anh` -> `hoa_than` (R3 -> R4) | **3** | **9** | **3 / 3 / 3** (`33.3%` weight each) |
| **TOTAL** | — | **2 steps** | — | — | **15** | **5 / 5 / 5** |

**File Hygiene (Hard Gate):**
- UTF-8 encoding, **zero BOM**, **UTF-8 NFC** normalized across the entire file, **LF (`\n`)** line endings only (never CRLF), 2-space indentation, single trailing newline.
- Pure JSON (no comments, no trailing commas).

---

## 2. Top-Level Pack Envelope

Each staging pack has **exact** top-level keys (no unknown extra keys):

```json
{
  "schema_version": 1,
  "pack_id": "pack_step1_na_bosses",
  "owner": "@tk-build-smith",
  "step": { },
  "bosses": [ ]
}
```

| Key | Type | Required | Rules |
|---|---|---|---|
| `schema_version` | `int` | Yes | Must be `1`. |
| `pack_id` | `string` | Yes | Must match filename stem (`pack_step1_na_bosses` or `pack_step2_ht_bosses`). |
| `owner` | `string` | Yes | Non-empty author/team handle (e.g. `@tk-build-smith`, `@tk-xianxia-expert`, `@tk-lore-advisor`). |
| `step` | `object` | Yes | Full step configuration + tempered buff + bilingual VI/EN strings (§3). |
| `bosses` | `array<object>` | Yes | Exact count: `6` for Step 1 (`pack_step1_na_bosses`), `9` for Step 2 (`pack_step2_ht_bosses`). |

---

## 3. Step Schema (`step`)

Every key below is **REQUIRED** on `step` (optional `bm_max` permitted if Step 1/2 differs from global `1.5`; no other unknown keys):

```json
{
  "id": "ket_dan_to_nguyen_anh",
  "from_realm": "ket_dan",
  "to_realm": "nguyen_anh",
  "name_vi": "Kết Anh Tiểu Lôi Kiếp",
  "name_en": "Nascent Soul Tribulation",
  "lore_vi": "Hai đợt kiếp vân tụ trên đỉnh đầu khi đan phá hóa anh...",
  "lore_en": "Two waves of tribulation clouds gather overhead as the Core shatters into a Nascent Soul...",
  "wave_count": 2,
  "pool_ramp": 1.35,
  "baseline_ref": {
    "off": 240.0,
    "ehp": 2100.0
  },
  "tempered_buff_w": 36.0,
  "targets": {
    "p_t_edge": 0.93,
    "p_t_edge_tol": 0.03,
    "p_t_edge_floor": 0.85,
    "p_t_base": 0.60,
    "p_t_base_tol": 0.05,
    "harness_n": 4000
  },
  "tempered_buff": {
    "source": "tribulation_tempered_na",
    "label_vi": "Anh Kiếp Tôi Luyện",
    "label_en": "Nascent-Tribulation Tempered",
    "mods": [
      { "stat": "attack_pct", "value": 18.0 },
      { "stat": "defense_pct", "value": 18.0 }
    ]
  }
}
```
*(Numbers above are illustrative placeholders — exact calibrated values come from `BUILD_SPEC.md` and `ENGINE_SPEC.md`.)*

### 3.1 Step Field Contracts

| Key | Type | Validation Rule |
|---|---|---|
| `id` | `string` | `ket_dan_to_nguyen_anh` (Step 1) or `nguyen_anh_to_hoa_than` (Step 2). |
| `from_realm` | `string` | Must exist in `assets/data/cultivation_realms.json` (`ket_dan` for Step 1, `nguyen_anh` for Step 2). |
| `to_realm` | `string` | Must exist in `assets/data/cultivation_realms.json` and satisfy `realm_index(to_realm) == realm_index(from_realm) + 1`. |
| `name_vi`, `name_en` | `string` | Non-empty Title Case step names (`vi != en`, crisp UI title, zero parenthetical bilingual mashups). |
| `lore_vi`, `lore_en` | `string` | 1–2 sentences of atmospheric step flavor, strict VI/EN 1:1 parity, passes all prose & glossary gates (§6). |
| `wave_count` | `int` | `2` for Step 1, `3` for Step 2 (`>= 1`, `<= len(bosses)`). |
| `pool_ramp` | `number` | `>= 1.0`, `bm_max <= pool_ramp`, and `bm_max * pool_ramp^(wave_count - 1) <= m_cap` (`10.0`). |
| `bm_max` *(optional)* | `number` | Defaults to global `1.5` from `tribulation_rules.json` when omitted; must satisfy `1.0 <= bm_max <= pool_ramp`. |
| `rest_pulses` *(optional)* | `int` | Defaults to global `8`; integer `>= 0`. |
| `pool_target` *(optional)* | `int` | Defaults to global `6`; integer `>= wave_count`. |
| `baseline_ref` | `object` | Exact keys `{"off": number > 0, "ehp": number > 0}`. Used by `TribulationRules.lint()` & `check_act11_tribulation.py` for per-step `r_b` and `kill_t` checks. |
| `tempered_buff_w` | `number` | `> 0.0` (Step 1: `<= 40.0 W`; Step 2: `<= 60.0 W`, per `RUBRIC_TRIBULATION.md` G2.7 & `ENGINE_SPEC.md` §1.1). |
| `targets` | `object` | Exact keys: `p_t_edge` (`0 < x <= 1`), `p_t_edge_tol` (`> 0`), `p_t_edge_floor` (`0 < x <= p_t_edge`), `p_t_base` (`0 < x < p_t_edge`), `p_t_base_tol` (`> 0`), `harness_n` (`int >= 2000`). |
| `tempered_buff` | `object` | Exact keys: `source` (**LOCKED per `ENGINE_SPEC.md` §1.2:** `"tribulation_tempered_na"` for Step 1, `"tribulation_tempered"` for Step 2 so both steps stack additively on `StatSheet` without breaking legacy tests!), `label_vi` (`8..36` chars), `label_en` (`10..42` chars, `vi != en`, zero inline bilingual mix), `mods` (non-empty array of `{"stat": string, "value": number > 0}`). |
| `tempered_buff.mods` | `array<object>` | Every `stat` must exist in `tribulation_rules.json:stat_power_weights` with weight `> 0`; every `value > 0`; total `sum(value * weight[stat]) <= step.tempered_buff_w + 1e-9` (`AC-TK-79`). |

---

## 4. Boss Schema (`bosses[]`)

Every object in `bosses[]` MUST carry these **exact 18 required keys** (and **MUST NOT** carry `equiv_realm` anywhere on the boss or inside `build`, per Rule 3 / Rule 6 / `AC-TK-74`):

```json
{
  "id": "tk_na_kim_loi_kiem_linh",
  "name_vi": "Kim Lôi Kiếm Linh",
  "name_en": "Golden-Thunder Sword Spirit",
  "lore_vi": "...",
  "lore_en": "...",
  "tactical_note_vi": "...",
  "tactical_note_en": "...",
  "provisional": false,
  "steps": ["ket_dan_to_nguyen_anh"],
  "weight": 1.0,
  "main_kind": "body",
  "boss_pool_mult": 1.15,
  "off_estimate": 110.0,
  "ehp_estimate": 1050.0,
  "off_shares": {
    "body": 0.65,
    "qi": 0.25,
    "soul": 0.10
  },
  "resist": {
    "phys": 25.0,
    "lightning": 35.0
  },
  "build": {
    "layers": [22, 16, 10, 4, 0],
    "n_body": 0.42,
    "n_qi": 0.38,
    "ward": {
      "ws_base": 65.0,
      "block": 2.4
    },
    "body": {
      "block": 1.8,
      "shield": 0.15
    },
    "purity": {
      "thunder": 70.0,
      "metal": 60.0
    },
    "divine_sense": 1.3,
    "stage_mult": 1.0,
    "arts": [
      { "lib": "iron-spark" },
      { "lib": "bleeding-slash" },
      { "lib": "anchor-drop" }
    ],
    "effects": []
  },
  "reward": {
    "kind": "material",
    "template": "loi_kich_moc",
    "qty": 2,
    "rarity": 4,
    "label_vi": "Lôi Kích Mộc ×2",
    "label_en": "Lightning-Struck Wood ×2"
  }
}
```
*(Optional boss metadata key `angle` may be added only if specified by `RUBRIC_PROSE.md`; otherwise keep to the exact 18 keys above so no stray fields drift into live JSON.)*

### 4.1 Boss Field Contracts

| Key | Type | Validation Rule |
|---|---|---|
| `id` | `string` | Unique `snake_case` matching `^tk_[a-z0-9_]+$`. Zero duplicates within or across packs. |
| `name_vi`, `name_en` | `string` | Non-empty Title Case boss titles (`vi != en`), **no parenthetical bilingual format** like `"Foo (Bar)"`, passes prose & glossary gates (§6). |
| `lore_vi`, `lore_en` | `string` | 1–2 sentences of grounded xianxia tribulation lore, strict VI/EN 1:1 semantic parity, zero title echo, zero stat parroting, bounded length per `RUBRIC_PROSE.md` (§6). |
| `tactical_note_vi`, `tactical_note_en` | `string` | Crisp 1-line counterplay/threat cue readable on `TribulationScreen` cards at `1280×720`; names real combat counterplay in in-universe xianxia register (zero Western RPG jargon), strict VI/EN 1:1 parity (§6). |
| `provisional` | `bool` | **MUST be `false`** (`strict bool`). |
| `steps` | `array<string>` | Non-empty array equal to `[step.id]` for the pack's step. |
| `weight` | `number` | Strictly `> 0.0` (`AC-TK-75`). Per-step `main_kind` weight shares must each be `<= kind_share_max` (`0.50`, target `33.3%` per kind). |
| `main_kind` | `string` | One of `"body"`, `"qi"`, `"soul"` (`AC-TK-77`). Must achieve the maximum value in `off_shares` (`off_shares[main_kind] >= max(body, qi, soul) - 1e-9` and `> 0`). |
| `boss_pool_mult` | `number` | `1.0 <= boss_pool_mult <= bm_max` (`AC-TK-68`). |
| `off_estimate` | `number` | `> 0.0`. Power band check (`AC-TK-70`): `r_b = (off_estimate * ehp_estimate) / (step.baseline_ref.off * step.baseline_ref.ehp)` MUST lie in `[band_min, band_max]` (`[0.10, 0.35]`). |
| `ehp_estimate` | `number` | `> 0.0`. Stall check (`AC-TK-71`): with `m_eff_last = min(m_cap, boss_pool_mult * pool_ramp^(wave_count - 1))`, `kill_t = (ehp_estimate * m_eff_last) / step.baseline_ref.off` MUST be `<= stall_time` (`60.0 s`). |
| `off_shares` | `object` | Exact keys `{"body": number, "qi": number, "soul": number}`: each in `[0.0, 1.0]`, `abs(sum - 1.0) <= 0.02`, and `soul <= soul_share_max` (`0.50`, `AC-TK-72`). |
| `resist` | `object` | Dictionary `{dtype: number}` where every key is in `CombatConstants.DTYPES`: `phys`, `elem`, `fire`, `cold`, `lightning`, `force`, `chaos`, `soul`, `light`. Recommended values in `[-50.0, 75.0]` (never `>= 90.0`). |
| `build` | `object` | `FighterCompiler.from_build_file()` payload (§4.2). **FORBIDDEN keys:** `equiv_realm`, `realm`, `name` (injected by `TribulationRunner.compile_boss()`). |
| `reward` | `object` | Survival reward choice (§4.3). |

### 4.2 Boss `build` Payload Contract (`BuildFileCompiler` + `TribulationRunner.compile_boss`)

`TribulationRunner.compile_boss()` sets `d["name"] = boss.id`, `d["realm"] = dest_realm`, scales `d["n_body"] *= m_eff` and `d["n_qi"] *= m_eff`, merges `boss.resist` onto `prof.resist`, and compiles via `FighterCompiler.from_build_file()`.

**Required keys inside `build`:**
- `layers`: array of 5 non-negative numbers (`[L0, L1, L2, L3, L4]`).
- `n_body`: number `> 0.0`.
- `n_qi`: number `> 0.0`.
- `arts`: array of **`2..5`** art objects (`AC-TK-73`).
  - Library art form: `{"lib": "<art_id>"}` (with optional overrides allowed by `BuildFileCompiler.ART_KEYS`), where `<art_id>` MUST exist in `assets/data/combat_library.json:arts`, MUST have effective `escape <= 0.0` (zero escape arts!), and effective `cooldown >= cooldown_min` (`0.5 s` from `combat_engine.json`).
  - Inline art form (discouraged when a real library art fits, but lint-supported): must carry valid `element` in `CombatConstants.ELEMENTS` (`""`, `fire`, `water`, `earth`, `metal`, `wood`, `ice`, `thunder`, `wind`, `light`, `dark`), `kind` in `["phys", "elem"]`, `c_art >= 0`, `0 <= cost_share <= 1`, `cooldown >= cooldown_min`, `charges >= 1`, `soul_part <= 0.85`, `escape == 0`.
  - **Anti-Clone Gate:** Zero duplicate art IDs within a single boss; zero identical art sets across bosses in the same step (and consult `RUBRIC_TRIBULATION.md` for overlap limits).

**Optional rich-build keys supported by `BuildFileCompiler.KEYS`:**
- `ward`: object with keys from `["model", "payload", "drain_base", "ws_base", "we", "layers", "block", "shield_prep_pts"]`.
- `body`: object with keys from `["block", "resistance", "shield", "layers"]`.
- `purity`: object `{element: number}` where keys are non-empty `CombatConstants.ELEMENTS` (`fire`, `water`, `earth`, `metal`, `wood`, `ice`, `thunder`, `wind`, `light`, `dark`) and values `>= 0`.
- `divine_sense`: number `> 0.0`.
- `stage_mult`: number `> 0.0` (typically `1.0`).
- `effects`: array of strings, each an exact live effect ID present in `assets/data/combat_effects.json:effects` (zero invented or misspelled effect IDs!).
- `modifiers`: array of `{"key": string, "value": number, "scope"?: array}` matching valid `combat_engine.json:CHARACTER_MODS` keys (e.g. `soul_res_pct`, `crit_chance_pct`, `evade_pct`, `accuracy_pct`, `status_resist_pct`, `tam_ma_resist_pct`, `body_shield_pct`, `ward_efficiency_pct`, etc. — exact list confirmed in `BUILD_SPEC.md`).
- `wards` (extra wards), `reserved`, `no_ward`, `counters`, `states`, `tags`, `stack_eff`, `stack_dur`, `meters`, `life`.
- **Forbidden keys inside `build`:** `equiv_realm`, `realm`, `name`, `resist` (keep `resist` at boss top-level to avoid duplication/override ambiguity).

### 4.3 Boss `reward` Contract (`_lint_boss_reward` + `_create_tribulation_reward_item`)

```json
{
  "kind": "treasure",
  "template": "thien_loi_dao_tuy",
  "qty": 1,
  "rarity": 5,
  "label_vi": "Thiên Lôi Đạo Tủy",
  "label_en": "Heaven-Thunder Dao Marrow"
}
```

| Key | Type | Required | Validation Rule |
|---|---|---|---|
| `kind` | `string` | Yes | One of `material`, `treasure`, `talisman`, `pill`, `herb`, `artifact`, `cong_phap` (must exist in `items_rarity.json:kind_offset`). |
| `template` | `string` | Yes | Must resolve in the live registry for `kind`: `items_materials.json:materials`, `items_treasures.json:treasures`, `crafting_talismans.json:talismans`, `items_recipes.json:recipes`, `items_herbs.json:herbs`, `items_artifacts.json:bases` OR `items_named.json:named`, `items_cong_phap.json:templates` *(Note to `@tk-engine`: `TribulationRules._template_exists()` currently inspects `"techniques"` instead of `"templates"` on `items_cong_phap` — align with `game_session.gd:8765` in Wave 3!)*. |
| `qty` | `int` | Yes | Integer `>= 1`. Non-stackable kinds (`treasure`, `herb`, `artifact`, `cong_phap`) MUST have **`qty == 1`** (`ENGINE_SPEC.md` §1.3 & `RUBRIC_TRIBULATION.md` G4.5); stackable bounds: `material` `2..6`, `pill` `1..3`, `talisman` `1..3`. |
| `rarity` | `int` | Yes | Integer in `1..6` (`items_rarity.json:rarity_max`), truthfully matching `items_rarity.json:kind_offset` (`Step 1`: `3..5`, zero R6; `Step 2`: `4..6`, zero R1–R3). |
| `label_vi` | `string` | Yes | `<= 42` chars. Exact canonical VI item name from `assets/data/l10n/vi/` + ` ×N` (Unicode `×`) **only** when `qty > 1` (omit suffix when `qty == 1`; zero parenthetical English). |
| `label_en` | `string` | Yes | `<= 48` chars. Exact canonical EN item name from `assets/data/l10n/en/` + ` ×N` (Unicode `×`) **only** when `qty > 1` (omit suffix when `qty == 1`; zero parenthetical VI). |
| `quality` | `int` | Optional (`pill` only) | Integer `0..3` (default `1` in `_create_tribulation_reward_item`). |
| `age` | `number` | Optional (`herb` only) | Positive float years (defaults to `mature_years` in Wave 3 `_create_tribulation_reward_item`). |
| `grade` | `int` | Optional (`artifact` only) | Integer `0..4` (default `3` when rolling a non-named artifact base). |
| `tier` | `int` | Optional (`talisman` / `artifact`) | Integer `0..4` (defaults to `player.realm_index` at claim time for scaled talismans & artifacts). |
| `element` | `string` | Optional (`artifact` only) | Optional canonical element key for rolled artifacts. |
| `way_id` | `string` | Optional (`treasure` `dao_slip` only) | Optional Way ID forwarded to `items.treasure(tpl, opts)`. |

- **Char Bounds (`RUBRIC_PROSE.md` §1):**
  - Boss `name`: `6..32` VI / `8..38` EN
  - Boss `lore`: `70..190` VI / `75..210` EN
  - Boss `tactical_note`: `35..110` VI / `40..120` EN
  - Step `name`: `10..42` VI / `12..48` EN
  - Step `lore`: `70..180` VI / `75..200` EN
  - `tempered_buff.label`: `8..36` VI / `10..42` EN
  - `reward.label`: `<= 42` VI / `<= 48` EN (canonical L10n item name + ` ×N` only when `qty > 1`)
- **Step-Level Uniqueness & Diversity:** Every boss within the same step MUST have a distinct `(kind, template)` reward pair, and each step MUST span `>= 3` distinct reward kinds (`RUBRIC_TRIBULATION.md` G4.1, G4.4). Avoid world-unique `items_named.json` records (`unique: true`).

---

## 5. Wave 3 Merge Output Contract (Owned Exclusively by `@tk-merger`)

Once both Wave 2 packs pass `check_act11_tribulation.py`, critic gates (`@tk-critic-builds`, `@tk-critic-prose`), and live `TribulationHarness.measure()`, `@tk-merger` performs a deterministic two-pass idempotent merge (`PASS2_BYTE_DIFFS: 0`) into exactly **6 live files** (subject to final `ENGINE_SPEC.md` confirmation):

1. **`assets/data/tribulation_rules.json`**
   - Preserves all backward-compatible top-level keys (`schema_version`, `tribulation_enabled`, `wave_count`, `pool_ramp`, `bm_max`, `m_cap`, `rest_pulses`, `band_min`, `band_max`, `stall_time`, `soul_share_max`, `kind_share_max`, `pool_target`, `tempered_buff_w`, `targets`, `baseline_ref`, `stat_power_weights`).
   - Updates `tribulation_steps` to `[step1 (ket_dan_to_nguyen_anh), step2 (nguyen_anh_to_hoa_than)]` with per-step `wave_count`, `pool_ramp`, `baseline_ref`, `tempered_buff_w`, `targets`, and `tempered_buff` (base `name` = `name_vi`, `lore` = `lore_vi`, `tempered_buff.label` = `label_vi`, or exact base-field convention locked in `ENGINE_SPEC.md`).
2. **`assets/data/tribulation_bosses.json`**
   - Contains all **15** hand-crafted bosses (`6` Step 1 + `9` Step 2), `provisional: false`, zero `equiv_realm`.
   - Base strings populated cleanly (no staging `_vi`/`_en` keys leaked into runtime mechanics; bilingual lookups live in Tier-2 L10n overlays per ADR-0010).
3. **`assets/data/l10n/vi/tribulation_rules.json`** & **`assets/data/l10n/en/tribulation_rules.json`**
   - Tier-2 sidecar overlay format (`schema_version: 1`, `locale: "vi"|"en"`, `domain: "tribulation_rules"`, `records: { "<step_id>": { "name", "lore", "tempered_buff_label" } }`).
4. **`assets/data/l10n/vi/tribulation_bosses.json`** & **`assets/data/l10n/en/tribulation_bosses.json`**
   - Tier-2 sidecar overlay format (`schema_version: 1`, `locale: "vi"|"en"`, `domain: "tribulation_bosses"`, `records: { "<boss_id>": { "name", "lore", "tactical_note", "reward_label" } }`).

**L10n CI Invariants (`tools/l10n/run_l10n_ci.py`):**
- All overlays live strictly under `assets/data/l10n/{vi,en}/` (NEVER top-level `assets/data/*.json`, keeping `data_bin_l10n_bytes == 0`).
- Zero printf specifiers (`%s`, `%d`, `%.1f`, etc.) in any overlay string (`OVERLAY_PRINTF_SPEC`).
- `K_collision == 0` under `tools/l10n/lint_glossary.py` (Glossary C1–C10).
- Zero mojibake, zero CJK/Hanzi characters, zero tofu under headless `font_check.gd` (`G_tofu == 0`).

---

## 6. Automated Prose, Parity & Quality Gates (`check_act11_tribulation.py`)

Once `@tk-engine` posts `ENGINE_SPEC.md` and `@tk-critic-prose` posts `RUBRIC_PROSE.md`, `@tk-merger` will build `tools/design/world/check_act11_tribulation.py` (with `--self-test` positive & negative unit suite) enforcing:

1. **Structural & Schema Gates:** exact top-level / step / boss / reward keys, `provisional == false`, zero `equiv_realm`, exact boss counts (`6` / `9`), `2/2/2` and `3/3/3` `main_kind` splits, zero duplicate boss IDs, zero duplicate `(kind, template)` rewards within a step.
2. **Engine Lint Parity (`AC-TK-68..79`):** `pool_ramp`, `bm_max`, `m_cap`, per-step `r_b ∈ [0.10, 0.35]`, last-wave `kill_t <= 60.0 s`, `soul_share <= 0.50`, `main_kind` == max `off_shares`, `kind_share <= 0.50`, `tempered_buff` W-cost `<= step.tempered_buff_w`, `2..5` valid `combat_library.json` arts, zero escape arts, `cooldown >= 0.5`, valid `combat_effects.json` effect IDs, valid `DTYPES` resists & `ELEMENTS` purities, and verified live reward templates across all 7 item registries.
3. **Anti-Clone Gate:** zero duplicate art IDs on one boss, zero identical art sets in a step, plus overlap check per `RUBRIC_TRIBULATION.md`.
4. **Prose, Glossary & VI/EN Parity Gates:**
   - UTF-8 NFC, zero BOM/CRLF/tabs/newlines, zero Hanzi/CJK, zero `{tokens}`, zero printf specifiers, zero BBCode/Markdown, zero `!`.
   - `lint_glossary.py` C1–C10 (`check_c6_c8=True`), zero bare Hán-Việt realm names in EN, zero `Kim Đan`/`golden core`, zero `Đan Điền`/`Dao Origin`, zero silver/gold currency.
   - Zero banned modernisms, Western RPG calques (`DPS`, `AoE`, `tank`, `debuff`, `buff`, `proc`, `meta`, `cooldown`, `mana`, `overdrive`, `geothermal`, etc.), hype adjectives, simile crutches (`tựa`, `như thể`, `as if`, `as though`, `like a`), novel-IP names, or UK spelling.
   - Exact length ceilings & UI conciseness bounds from `RUBRIC_PROSE.md` (`TribulationScreen` at `1280×720`), zero title echo in `lore`, numeric/qty parity between `vi` and `en`, and anti-snowclone Jaccard check across bosses.
