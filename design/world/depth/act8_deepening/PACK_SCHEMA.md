# Act VIII Staging Pack Schema (`pack_act8_*.json`)

Authoritative schema, engine contracts, and QA checklist for **Act VIII: Roots, Laws & Ascension** (`design/world/depth/act8_deepening/`).
Validated by `python -I tools/design/world/check_act8_packs.py --all` (or `<pack.json ...>`).
Merged ONLY in Wave 3 by `@act8-merger` via `python -I tools/design/world/merge_act8.py --all`.

---

## 1. Top-Level Pack Envelope & Author Ownership

Each author writes ONE UTF-8 (NFC) JSON file under `design/world/depth/act8_deepening/`. Omit domain sections you do not own (omitted sections default to empty).

```json
{
  "schema_version": 1,
  "pack_id": "pack_act8_origins",
  "owner": "@origins",
  "stories": [],
  "story_events": [],
  "pulse_templates": [],
  "hook_templates": [],
  "quest_templates": [],
  "scripted_world_events": [],
  "cast_life_scenarios_add": [],
  "world_flag_lines_add": [],
  "bond_lines_add": [],
  "person_lines_add": {},
  "dialogue_lines_add": {},
  "regional_rumours_add": [],
  "l10n_vi": {
    "events_stories": {},
    "events_templates": {},
    "events_hooks": {},
    "quest_templates": {},
    "world_scripted_events": {},
    "npc_dialogue_lines": {}
  },
  "l10n_en": {
    "events_stories": {},
    "events_templates": {},
    "events_hooks": {},
    "quest_templates": {},
    "world_scripted_events": {},
    "npc_dialogue_lines": {}
  }
}
```

### Disjoint Pack Filenames & Mandatory ID Prefixes (`CROSSLINK_CONTRACT.json`)

| Author | Pack Filename | Mandatory ID Prefixes | Track Contract |
|---|---|---|---|
| `@origins` | `pack_act8_origins.json` | Stories `story_a8o_01..06`, Story events `st_a8o_*`, Pulses `ev_a8p_01..18`, Hooks `ev_a8h_01..18`, Quests `qt_a8_01..09` | Every story, pulse & hook MUST gate on `"origin"` (`tan_tu` / `gia_toc` / `tong_mon`) |
| `@hoa-than` | `pack_act8_hoa_than.json` | Stories `story_a8h_01..08`, Story events `st_a8h_*`, Pulses `ev_a8p_19..24`, Hooks `ev_a8h_19..24`, Quests `qt_a8_10..17`, CastLife `cl_a8_01..04`, SWEs `swe_a8_01..02` (`SWE-a8-01..02-*`), WFLs `wfl_291_a8_*..wfl_298_a8_*` | Every story MUST gate on `realm_min >= 4` (`4` or `"hoa_than"`) |
| `@dao-ways` | `pack_act8_dao_ways.json` | Stories `story_a8w_01..12`, Story events `st_a8w_*`, Hooks `ev_a8h_25..36`, WFLs `wfl_299_a8_*..wfl_310_a8_*` | Cover all 12 uncovered Dao Ways locked in `CROSSLINK_CONTRACT.json` |

> **Check `CROSSLINK_CONTRACT.json`** for the exact locked `wfl_*` start index (live `npc_dialogue_lines.json` currently ends at `wfl_290_*`), the 12 Dao Way IDs, and shared `ov_act8_*` world flags. Every ID must be globally unique against live `assets/data/*.json` AND across all Act VIII packs.

---

## 2. Mandatory Engine Learnings (Act VII Review R1/R2 — Get Right on Draft 1)

1. **Use the native `origin` condition predicate — NEVER `has_trait`!**
   - Supported in `EventConditions` (`src/gameplay/events/event_conditions.gd`) for stories, pulses, hooks, weight_mods, and choice `show_conditions`:
     ```json
     {"type": "origin", "value": "tan_tu"}
     ```
   - Valid values: `"tan_tu"`, `"gia_toc"`, `"tong_mon"` (single string or non-empty array of strings).
   - **FORBIDDEN**: `{"type": "has_trait", "value": "tan_tu"}` — Gen-1 mistake; `check_act8_packs.py` hard-fails it (`ORIGIN_VIA_HAS_TRAIT`).

2. **`npc_id` vs `story_anchor_id` (`event.npc` vs `story.scopes.other`)**
   - Stage-local `event.npc` resolves to `npc_id` → populates `{npc}`, `{npc_realm}`, `{npc_history}` and `combat.enemy: "event_npc"`.
   - Story-level `story.scopes.other` resolves to `story_anchor_id` → populates `{other}`, `{other_realm}`, `{other_history}` and `combat.enemy: "other"` (and automatically serves as `{npc}` fallback on stages that do NOT declare `event.npc`).
   - **Rule**: Do **NOT** add `story.scopes.other` unless `{other}` is genuinely a recurring story anchor OR genuinely distinct from stage-local `{npc}`! Never duplicate the exact same `cast_key` in both `story.scopes.other` and `event.npc`.

3. **`mercy_allowed: false` REQUIRED on Non-Final Cast/Named Combat**
   - When `mercy_allowed` is `true` (or `mercy_choice: true` is set on the event), winning combat opens the lethal finish/spare prompt (`event_resolver.gd:493`). If the player kills a `cast_key` or named avatar mid-story, later stages expecting them alive softlock or break immersion.
   - **Rule**: Any combat check on a **non-final stage** (any choice whose `always`, `success`, or `failure` transitions via `story_stage`) targeting a `cast_key` or named avatar MUST explicitly set `"mercy_allowed": false` and MUST NOT set `"mercy_choice": true`.

4. **Flexible Play-Depth (`3`, `4`, or `5` Stages) & True Branching DAGs — Structural Variety Enforced**
   - Act VIII stories MUST have a **longest play-depth of `3`, `4`, or `5` stages** from `stages[0]` to `story_end` — NOT a monotonous 4-stage factory mold!
   - **Branching DAGs supported (up to `8` total stage nodes in `story.stages[]`)**: True multi-stage forking graphs modeled on `story_a5_02`/`story_a5_03` (e.g., `s1 -> s2 -> (s3_a -> s4_a | s3_b -> s4_b)` = 6 nodes, play-depth `4`; or `s1 -> s2 -> (s3_a -> s4_a | s3_b -> s4_b) -> s5` = 7 nodes, play-depth `5`) pass cleanly!
   - **Hard rule**: Each author pack (`>= 2` stories) MUST use at least **2 distinct play-depths** from `{3, 4, 5}` across its stories (e.g., mix 3-stage tight moral crucibles, 4-stage branching investigations, and 5-stage slow-burn legacies).
   - Every story still requires:
     - Choice-condition-aware DFS zero-dead-end / zero-softlock proof (every reachable stage has >= 1 unconditional, zero-cost choice reaching `story_end` on ALL check outcomes).
     - Meaningful `var_cmp` variable payoff where variables are declared.
     - Contract #4 `visible_when_locked: true` rules (see Section 4).

5. **Valid Catalog IDs & Effect Constraints ONLY**
   - **`talisman`**: Use key `"talisman"` (NEVER `"talisman_id"`), ID from `assets/data/crafting_talismans.json` ONLY (`hoa_cau`, `kim_cuong`, `thanh_tam`, `liet_hoa_phu`, `canh_kim_phu`, `doc_sat_phu`, `thiet_cot_phu`, `huyen_thuan_phu`, `than_hanh`, `an_than`, `suc_dia` — **NEVER `pha_canh`**, which is a banned `co_duyen` effect!). Set `"qty"` in `1..2`.
   - **`market_shock`**: `"good_kind"` MUST be one of `herb`, `ore`, `beast`, `special`, `pill`, `talisman`, `artifact`. Optional `"sect"` must be a valid sect key.
   - **NPC `archetype` & Beasts**: Generated NPC `"archetype"` MUST be from `assets/data/world_generation.json` (`dan_su`, `kiem_tu`, `linh_thuc_su`, `phap_tu`, `tan_tu`, `the_tu`, `tran_su` — NEVER invented keys like `sect_disciple` or `bandit`!). For spirit-beast fights, use native `{"mode": "beast"}`.
   - **`sect_attitude`**: Both `"sect"` and `"other_sect"` MUST be valid keys from `assets/data/world_continent.json`.
   - **ZERO repeatable `tree_point`**: `{"type": "tree_point", ...}` is **FORBIDDEN** on any repeatable pulse/hook (unless `once_per_life: true`) and on any story lacking `once_per_world: true` or `once_per_life: true`.
   - **`on_arrive` hijack guard**: Early-realm (`realm_min < 2` or unbounded) `on_arrive` stories MUST include a top-level `place_kind` or `place_owner` filter (prevents hijacking `ev_dao_trial_hoa` and peak trials).

6. **Anti-Snowclone Rule (`Jaccard < 0.65`)**
   - Quest `offer_text` variants (both **within** the same template AND **across** templates) MUST have word-token Jaccard similarity `< 0.65` in **both VI and EN** (measured after stripping `{placeholders}`).
   - Story Stage-1 opening `text` (`stages[0]`) across all stories MUST also have Jaccard similarity `< 0.65` in **both VI and EN**.

7. **Restrained Weight Balance**
   - Act VIII **pulses** (`pulse_templates`, `kind != "followup_only"`): `weight` MUST be in **`4..10`**.
   - Act VIII **hooks** (`hook_templates`, `kind != "followup_only"`): `weight` MUST be in **`6..12`**.

---

## 3. Per-Domain Record Shapes & Exact L10n Parity

All base narrative strings in `assets/data/*.json` are **Vietnamese (VI)**. Every authored narrative domain MUST provide 1:1 matching records in **both** `l10n_vi` and `l10n_en` with identical non-address `{tokens}`.

### 3.1 `stories` & `story_events` → `assets/data/events_stories.json`
- **Story (`stories[]`)**:
  ```json
  {
    "id": "story_a8o_01",
    "name": "Tiêu Đề Chuỗi Sự Kiện",
    "priority": false,
    "once_per_world": true,
    "npc_capable": false,
    "budget_mult": 2.4,
    "items_max": 3,
    "timeout_seasons": 24,
    "start": {
      "mode": "hook",
      "hook": "on_arrive",
      "conditions": {
        "type": "all",
        "items": [
          {"type": "origin", "value": "tan_tu"},
          {"type": "place_kind", "value": ["market", "town"]}
        ]
      }
    },
    "scopes": {
      "other": {"mode": "cast_key", "key": "manh_da_vu"}
    },
    "variables": {"trust": {"init": 0, "min": -3, "max": 5}},
    "stages": [
      {"id": "s1", "event_id": "st_a8o_01_1", "wait_seasons": 0},
      {"id": "s2", "event_id": "st_a8o_01_2", "wait_seasons": 2},
      {"id": "s3", "event_id": "st_a8o_01_3", "wait_seasons": 2}
    ],
    "log_done": "{root} đã khép lại món nợ năm xưa tại {place}.",
    "log_failed": "{root} quay lưng khỏi giao kèo tại {place}.",
    "log_timeout": "Dấu vết năm xưa tan biến trước khi {root} kịp quay lại."
  }
  ```
  - `budget_mult` in `(0.0, 3.0]`; `items_max` in `0..4`; play-depth in `3..5` (`<= 8` total stage nodes for branching DAGs).
  - Stage transitions: `{"type": "story_stage", "stage": "<id>"}` and `{"type": "story_end", "status": "done" | "failed"}`.
- **Story Event (`story_events[]`)**:
  - `kind: "story"`, `title` (`<= 80`), `text` (`<= 900`), optional `log` (`<= 900`), `choices` (`2..4`).
  - Supported tokens: `{player}`, `{root}`, `{place}`, `{region}`, `{sect}`, `{npc}`, `{other}`, `{story_name}`, `{root_realm}`, `{npc_realm}`, `{other_realm}`, `{npc_history}`, `{other_history}`, `{var:<name>}`.
- **L10n (`l10n_{vi,en}.events_stories`)**:
  - Story key `story.id`: `{"name", "log_done", "log_failed", "log_timeout"}`.
  - Event key `event.id`: `{"title", "text", "log"? , "choices": [{"label", "success": {"text"}, "failure"?: {"text"}}]}` (exact choice count & order).

### 3.2 `pulse_templates` → `events_templates.json` & `hook_templates` → `events_hooks.json`
- **Pulse**: `id: "ev_a8p_..."`, `kind: "pulse"` (or `"followup_only"`), `weight` in `4..10`, `place_kinds` from `allowed_place_kinds`, `npc`, `choices` (`2..4`).
- **Hook**: `id: "ev_a8h_..."`, `kind: "hook"`, `hook` in `allowed_hooks`, `weight` in `6..12`, `place_types` empty/omitted on `on_talk` / `interaction`.
- **L10n (`l10n_{vi,en}.events_templates` / `events_hooks`)**: keyed by `id` with exact event L10n shape.

### 3.3 `quest_templates` → `assets/data/quest_templates.json`
- Validated against `src/gameplay/quests/quest_validator.gd` + `assets/data/quest_rules.json`:
  - `id: "qt_a8_..."`, `name`, `tier` (`errand` | `ordinary` | `major` | `legendary`), `offer_kinds` (subset of `person`, `sect`, `board`), `place_kinds`, `realm_min`/`realm_max` (`0..4`, `legendary` needs `realm_max >= 2`), `offer_text` (non-empty `list[str]`, Jaccard `< 0.65` within & across templates!), `stake_text` (required non-empty for `person`/`sect`), `slots`, `params` (`cash_share <= 0.20`, `mission_seasons` in `[1, 4]`), `stages`, `outcomes`, optional `rare_reward`.
  - Tier caps:
    - `errand`: `2..3` stages, `deadline_max: 12`, `world_effects_max: 1`, `board_allowed: true`, `rare_rewards: false`.
    - `ordinary`: `2..5` stages, `deadline_max: 20`, `world_effects_max: 1`, `board_allowed: true`, `rare_rewards: false`.
    - `major`: `4..5` stages, `deadline_max: 32`, `world_effects_max: 3`, `board_allowed: false`, `rare_rewards: true`, `above_cap_item: false`.
    - `legendary`: `5` stages, `deadline_max: 40`, `world_effects_max: 3`, `board_allowed: false`, `rare_rewards: true`, `above_cap_item: true`.
  - Stages: `kind` in `event | visit | deliver | craft | mission | reach | defeat`; `<= 1` `reach`; `>= 1` stage costing `>= 1` season; `sum(window) + 4 <= deadline_max`; `window` in `[max(1, s_i), 12]`; final stage cannot use `if_target_lost: "skip"`; `recipe` reward DISABLED.
  - Outcomes: Rule 15/18 directionality (`completed` helps offerer / harms adversary; `failed` reverses; `person`/`sect` MUST have `>= 1` `completed` gain for offerer's side). `death` requires `on: "completed"` + `defeat` stage.
  - Tokens: `{name}`, `{offerer}`, `{place}`, `{target_person}`, `{target_place}`, `{adversary}`, `{sect}`.
- **L10n (`l10n_{vi,en}.quest_templates`)**: keyed by `id`: `{"name", "stake_text"?, "offer_text": [...], "stages": [{"title", "text": [...]}]}`.

### 3.4 `scripted_world_events` → `assets/data/world_scripted_events.json`
- `id: "swe_a8_..."`, `year` in `1200..1349`, `season` in `0..3`, optional `cast_key`, `sect`, **`requires_alive: []`** (probe-safety: must be empty so 100% of SWEs fire in the 150-year probe even if a cast member dies), and non-empty `branches[]` with a mandatory unconditional fallback branch (`requires_flags: []`, `forbidden_flags: []`).
- Branch fields: `branch_id`, `requires_flags`, `forbidden_flags`, `headline_vi`, `headline_en`, `mutations`, `chronicle` (`id: "SWE-a8-..."`, `tier`, `kind: "scripted_world_event"`, `text_vi`, `text_en`, `people`, `sects`, `place`).
- Valid `mutations` keys ONLY: `person`, `awaken_dao`, `realm`, `stage`, `rank`, `home`, `add_tech`, `grant_traits`, `set_coping`, `grant_gear`, `ties_add`, `set_world_flags`, `clear_world_flags`, `sect_relations`, `market_shock`, `reveal_places`, `place_scar`, `sect_diplomacy`, `sect_war_start`, `sect_war_end`, `trade_partnership`, `royal_marriage`, `vassal_loyalty`, `region_qi_shift`, `great_project_start`, `technique_dissemination`.
- **Formula H**: ZERO money minting (`linh_thach`, `treasury`, `money`, `gold` FORBIDDEN).
- **L10n (`l10n_{vi,en}.world_scripted_events`)**: keyed by `branch.chronicle.id`: `{"text": "...", "headline": "..."}`.

### 3.5 `cast_life_scenarios_add` → `assets/data/cast_life_events.json`
- `id: "cl_a8_..."`, `category` in `{"bond", "cultivation", "expedition", "war"}`, `year_min <= year_max`, `actors[]` (valid `cast_keys`, `sects`, `traits_any`), `outcomes[]` (`id`, `weight > 0`, `headline_vi/en`, `text_vi/en`, optional mutations).
- Tokens ONLY: `{a}`, `{b}`, `{c}`, `{sect_a}`, `{sect_b}`, `{place}` (100% VI/EN parity).
- **Formula H**: ZERO money minting. Merger automatically registers new `cast_keys` in `featured_cast` and generates `l10n/{vi,en}/cast_life_events.json:records["scenario.<id>.<outcome_id>"]`.

### 3.6 `world_flag_lines_add` (and Dialogue Additions) → `assets/data/npc_dialogue_lines.json`
- `world_flag_lines_add[]`:
  ```json
  {
    "id": "wfl_291_a8_slug",
    "verbs": ["greet", "news"],
    "results": ["accept"],
    "requires_flags": ["ov_act8_..."],
    "forbidden_flags": [],
    "sect_keys": [],
    "region_ids": [],
    "tones": [],
    "exclude_cast_keys": ["manh_da_vu"],
    "text": "VI dialogue line..."
  }
  ```
  - `requires_flags` MUST be non-empty.
  - `exclude_cast_keys` MUST list any cast member named in `text` (anti-self-gossip check).
- Tokens ONLY: `{you}`, `{self}`, `{npc}`, `{player}`, `{realm}`, `{place}`, `{sect}`, `{history}`, `{rumour}`, `{target}`, `{item}`, `{amount}`, `{lesson}`, `{vocative}`, `{vocative_lead}`. Never write `{vocative_lead}{you}` in VI.
- **L10n (`l10n_{vi,en}.npc_dialogue_lines`)**: parallel top-level `world_flag_lines` (and `bond_lines` / `person_lines` / `lines` / `regional_rumours` if used) matching base IDs and lengths 1:1.

---

## 4. Hard QA Checklist (Enforced by `check_act8_packs.py`)

1. **`events_budgets.json` Limits**:
   - `2 <= len(choices) <= 4`; `len(always) <= 3`; `len(success.effects) <= 3`; `len(failure.effects) <= 3`.
   - `len(title) <= 80`, `len(choice.label) <= 80`, `len(text) <= 900`, `len(log) <= 900`, `len(outcome.text) <= 900` on **BOTH VI & EN**.
   - `stat` check `difficulty` in `5..95`, `stat` in `{ngo_tinh, can_cot, than_hon, khi_van, dao_tam, mi_luc}`.
   - ZERO `co_duyen_effects` (`breakthrough_pill`, `plan_herb`, `talisman:pha_canh`); ZERO `player_only_effects` on `npc_capable: true`.
   - Formula H: positive `linh_thach` MUST declare `source` in `{commons, stash, victim, sect, other_purse}`.
   - At least 1 unconditionally open, zero-cost (`linh_thach >= 0`) choice on every event.
2. **Contract #4 (`visible_when_locked: true`)**:
   - Non-empty `show_conditions`; forbidden on `npc_capable: true`; zero runtime-only keys (`locked`, `_lock_stamped`, `special_branch`, `lock_reason_*`, `unlock_reason_*`).
   - `lock_hint_vi` and `lock_hint_en` MUST come as a pair (`<= 120` chars, **exact `count(':') == 1`**, starting with `"Cần...:"` / `"Requires...:"`), mandatory whenever `show_conditions` has an opaque predicate (`has_flag`, `person_alive`, `var_cmp`, or `not` other than `not(sect_at_war)`).
3. **Glossary, L10n & Prose Bans**:
   - ZERO `"Kim Đan"` / `"Kim Dan"` (use `Kết Đan` / `Core Formation`).
   - ZERO `"Đan Điền"` (use `Đạo Nguyên` / `Dao Source`).
   - ZERO `"Dao Origin"` (use `Dao Source` / `Đạo Nguyên`).
   - ZERO `"secret realm"` (use `Secret Domain` / `Bí Cảnh`).
   - ZERO bare Hán-Việt realms in EN (`Qi Refining`, `Foundation Establishment`, `Core Formation`, `Nascent Soul`, `Deity Transformation`).
   - ZERO `"silver"` used as currency in EN (use spirit stones / `linh thạch`).
   - ZERO `({*_realm})` parenthetical realm tokens.
   - ZERO clichés (`jade slip`, `ngọc giản`, `nods warmly`, `back two/three paces/steps`).
   - ZERO CJK/Hanzi (`\u4e00-\u9fff`), ZERO printf (`%s`, `%d`, `%f`), ZERO Glossary C1–C10 violations, UTF-8 NFC only.
4. **No Environment / Spatial / Multi-Fighter Combat Conditions**:
   - ZERO terrain/weather `ground_tags` or environment-gated fight mechanics (`no-environment-conditions`).
   - ZERO spatial/position or multi-fighter rules in combat choices (`no-spatial-fight`).
