# Act VII Staging Pack Schema (`pack_act7_*.json`)

Authoritative schema and QA contract for all Act VII (`2026-12-06`) staging packs under `design/world/depth/act7_2026_12_06/`.
Validated by `python -I tools/design/world/check_act7_packs.py <pack.json ...>` (or `--all`).

---

## 1. Top-Level Pack Envelope

Each staging pack is a single UTF-8 (NFC) JSON object. Include only the domain sections your worker owns (omitted sections default to empty).

```json
{
  "schema_version": 1,
  "pack_id": "pack_act7_endgame",
  "owner": "@endgame",
  "stories": [],
  "story_events": [],
  "pulse_templates": [],
  "hook_templates": [],
  "quest_templates": [],
  "scripted_world_events": [],
  "dialogue_lines_add": {},
  "person_lines_add": {},
  "world_flag_lines_add": [],
  "bond_lines_add": [],
  "regional_rumours_add": [],
  "place_lore_deepen": [],
  "cast_life_scenarios_add": [],
  "world_names_add": {},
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

### Worker ID Prefix & File Ownership (`CROSSLINK_CONTRACT.json`)

| Worker | Pack Filename(s) | Mandatory ID Prefixes |
|---|---|---|
| `@endgame` | `pack_act7_endgame*.json` | Stories `story_a7e_*`, Story events `st_a7e_*` |
| `@origins-sects` | `pack_act7_origins_sects*.json` | Stories `story_a7o_*`, Story events `st_a7o_*` |
| `@loop-hooks` | `pack_act7_loop_hooks*.json` | Pulses `ev_a7p_*`, Hooks `ev_a7h_*` |
| `@late-quests` | `pack_act7_late_quests*.json` | Scripted events `swe_a7_*` (chronicles `SWE-a7-*`), Quests `qt_a7_*` |
| `@dialogue-names` | `pack_act7_dialogue_names*.json` | World-flag lines `wfl_137_*`..`wfl_999_*`, Bond lines `bl_69_*`..`bl_999_*`, Regional rumours `rr_81_*`..`rr_120_*` |

### Wave 2 ID Prefixes (`CROSSLINK_CONTRACT_W2.json`)

| Worker | Wave 2 Pack Filename(s) | Mandatory Wave 2 ID Prefixes / Targets |
|---|---|---|
| `@endgame` | `pack_act7_w2_dao_and_sequels.json` | Stories `story_a7w_01..16`, Story events `st_a7w_*` |
| `@origins-sects` | `pack_act7_w2_final_sects_and_places_a.json` | Stories `story_a7m_01..06`, Story events `st_a7m_*`, `place_lore_deepen` (`places_to_deepen_batch_a`, Regions 1..10) |
| `@loop-hooks` | `pack_act7_w2_hooks_and_places_b.json` | Pulses `ev_a7p_41..56`, Hooks `ev_a7h_91..114`, `place_lore_deepen` (`places_to_deepen_batch_b`, Regions 11..20) |
| `@dialogue-names` | `pack_act7_w2_dialogue_and_rumours.json` | `wfl_157..186`, `bl_85..104`, `rr_81..120`, next 80 `person_lines_add` |
| `@late-quests` | `pack_act7_w2_cast_life_and_quests.json` | `cl_a7_01..20`, `qt_a7_25..42`, `swe_a7_25..36`, `SWE-a7-25..36-*` |

Every ID must be globally unique against live `assets/data/*.json` AND across all Act VII packs.

---

## 2. Per-Domain Record Shapes & Exact L10n Overlay Parity

All base narrative strings in `assets/data/*.json` are **Vietnamese (VI)**. Every authored narrative domain (except `world_names`, which has no sidecar overlay) MUST provide exact matching records in **both** `l10n_vi` and `l10n_en`.

### 2.1 `stories` & `story_events` -> `assets/data/events_stories.json`
- **Story record (`stories[]`)**:
  ```json
  {
    "id": "story_a7e_example",
    "name": "Tiêu Đề Chuỗi Sự Kiện",
    "priority": false,
    "once_per_world": true,
    "npc_capable": false,
    "budget_mult": 2.5,
    "items_max": 3,
    "timeout_seasons": 24,
    "start": { "mode": "hook", "hook": "on_arrive", "conditions": { ... } },
    "scopes": {
      "other": { "mode": "cast_key", "key": "manh_da_vu" },
      "sect": { "mode": "named_key", "key": "thinh_vu" }
    },
    "variables": { "resolve": { "init": 0, "min": 0, "max": 5 } },
    "stages": [
      { "id": "s1", "event_id": "st_a7e_example_1", "wait_seasons": 0 },
      { "id": "s2", "event_id": "st_a7e_example_2", "wait_seasons": 2, "conditions": { ... } }
    ],
    "log_done": "{root} đã hoàn thành chuỗi sự kiện.",
    "log_failed": "{root} thất bại trong chuỗi sự kiện.",
    "log_timeout": "Cơ duyên khép lại khi {root} chưa kịp hồi đáp."
  }
  ```
  - `budget_mult`: `> 0.0` and `<= 3.0` (`chain_budgets.m_story_max`).
  - `items_max`: `<= 4` (`chain_budgets.story_items_max`).
  - Every stage `event_id` MUST exist in `story_events` (or live `events_stories.json`).
  - Stage transitions use effects `{"type": "story_stage", "stage": "<stage_id>"}` and `{"type": "story_end", "status": "done" | "failed"}`.
- **Story event record (`story_events[]`)**:
  - `kind: "story"`, `id: "st_a7e_..."` / `"st_a7o_..."`, `title` (`<= 80` chars), `text` (`<= 900` chars), optional `log` (`<= 900` chars), `choices` (`2..4`).
  - Supported tokens: `{player}`, `{root}`, `{place}`, `{region}`, `{sect}`, `{npc}`, `{other}`, `{story_name}`, `{root_realm}`, `{npc_realm}`, `{other_realm}`, `{npc_history}`, `{other_history}`, `{var:<name>}`.
- **L10n (`l10n_vi.events_stories` & `l10n_en.events_stories`)**:
  - For each `story.id`: `{"name": "...", "log_done": "...", "log_failed": "...", "log_timeout": "..."}`
  - For each `event.id`: `{"title": "...", "text": "...", "log": "..." (if base has log), "choices": [{"label": "...", "success": {"text": "..."}, "failure": {"text": "..."} (if base has failure)}]}` (same choice count & order as base).

### 2.2 `pulse_templates` -> `assets/data/events_templates.json` & `hook_templates` -> `assets/data/events_hooks.json`
- **Pulse (`pulse_templates[]`)**: `id: "ev_a7p_..."`, `kind: "pulse"` (or `"followup_only"`), `weight > 0`, `place_kinds: [...]` (from `allowed_place_kinds`), optional `conditions`, `weight_mods`, `npc`, `npc_capable`, `cooldown_seasons`, `once_per_life`, `title`, `text`, optional `log`, `choices` (`2..4`).
- **Hook (`hook_templates[]`)**: `id: "ev_a7h_..."`, `kind: "hook"`, `hook` in `allowed_hooks` (`on_arrive`, `on_travel_stretch`, `on_discover`, `on_breakthrough`, `on_realm_enter`, `on_join_sect`, `on_leave_sect`, `on_rank_change`, `on_known_death`, `on_fight_end`, `on_secret_realm`, `on_tribulation_end`, `on_talk`, `on_season_start`, `on_year_start`, `interaction`), `weight > 0`, `place_types` MUST be empty/omitted on `on_talk`/`interaction`.
- **L10n (`l10n_{vi,en}.events_templates` / `l10n_{vi,en}.events_hooks`)**: keyed by `template.id` with exact event L10n shape (`title`, `text`, optional `log`, `choices[{label, success:{text}, failure?:{text}}]`).

### 2.3 `quest_templates` -> `assets/data/quest_templates.json`
- Required fields (validated against `src/gameplay/quests/quest_validator.gd` + `assets/data/quest_rules.json`):
  - `id: "qt_a7_..."`, `name`, `tier` (`errand` | `ordinary` | `major` | `legendary`), `offer_kinds` (non-empty subset of `person`, `sect`, `board`), `place_kinds` (subset of `quest_rules.allowed_place_kinds`), `realm_min`/`realm_max` (`0..4`, `realm_min <= realm_max`; `legendary` requires `realm_max >= 2`), `offer_text` (non-empty `list[str]`), `stake_text` (required non-empty when `person` or `sect` in `offer_kinds`), `slots` (bind in `allowed_slot_binds`; `board` cannot require non-optional `adversary`), `params` (`cash_share <= 0.20`, `mission_seasons` in `[1, 4]`), `stages`, `outcomes`, optional `rare_reward`.
  - Tier constraints:
    - `errand`: `2..3` stages, `deadline_max: 12`, `world_effects_max: 1`, `board_allowed: true`, `rare_rewards: false`.
    - `ordinary`: `2..5` stages, `deadline_max: 20`, `world_effects_max: 1`, `board_allowed: true`, `rare_rewards: false`.
    - `major`: `4..5` stages, `deadline_max: 32`, `world_effects_max: 3`, `board_allowed: false`, `rare_rewards: true`, `above_cap_item: false`.
    - `legendary`: `5` stages, `deadline_max: 40`, `world_effects_max: 3`, `board_allowed: false`, `rare_rewards: true`, `above_cap_item: true`.
  - Stage constraints: `kind` in `event | visit | deliver | craft | mission | reach | defeat`; `<= 1` `reach` stage; `>= 1` stage costing `>= 1` season; `sum(stage_windows) + 4 <= tier.deadline_max`; `stage_window` in `[max(1, s_i), 12]`; `if_target_lost` in `orphan | skip | drop` (final stage cannot use `skip`); non-final `<= 3` effects, final `<= 6` effects; `recipe` reward is DISABLED.
  - Outcome constraints: `on` in `completed | failed`; `role` in `offerer | adversary | offerer_ties | adversary_ties | offerer_sect | adversary_sect`; `effect` in `wealth | standing | injury | rank | death` respecting `min_tier`, allowed `roles`, field rule (`amount_or_share` / `amount` / `none`), bounds (`|amount_share| <= 0.50`, `injury` in `(0, 0.40]`, `|standing| <= 10`), `death` only on `completed` with a `defeat` stage, and **Rule 15/18 directionality** (`completed` helps offerer / harms adversary; `failed` reverses; `person`/`sect` quests MUST have `>= 1` `completed` gain for offerer's side).
  - Supported tokens: `{name}`, `{offerer}`, `{place}`, `{target_person}`, `{target_place}`, `{adversary}`, `{sect}`.
- **L10n (`l10n_{vi,en}.quest_templates`)**: keyed by `template.id`:
  ```json
  {
    "name": "...",
    "stake_text": "...",
    "offer_text": ["..."],
    "stages": [ { "title": "...", "text": ["..."] } ]
  }
  ```

### 2.4 `scripted_world_events` -> `assets/data/world_scripted_events.json`
- Required fields (validated against `src/gameplay/world/scripted_world_events.gd`):
  - `id: "swe_a7_..."`, `year` in `1300..1349`, `season` in `0..3` (`0=Spring, 1=Summer, 2=Autumn, 3=Winter`), optional `cast_key`, `sect`, `requires_alive: [cast_key, ...]`, non-empty `branches[]`.
  - Each branch: `branch_id` (unique within event), `requires_flags: [...]`, `forbidden_flags: [...]`, `headline_vi`, `headline_en`, `mutations: {...}`, `chronicle: {"id": "SWE-a7-...", "tier": "annal"|"era"|"milestone", "kind": "scripted_world_event", "text_vi": "...", "text_en": "...", "people": [...], "sects": [...], "place": <cid_or_null>}`.
  - Include a final fallback branch (empty `requires_flags`) so the event never stalls as `skipped_no_branch` unless intentional.
  - **Valid `mutations` keys ONLY**: `person`, `awaken_dao`, `realm`, `stage`, `rank`, `home`, `add_tech`, `grant_traits`, `set_coping`, `grant_gear`, `ties_add`, `set_world_flags`, `clear_world_flags`, `sect_relations`, `market_shock`, `reveal_places`, `place_scar`, `sect_diplomacy`, `sect_war_start`, `sect_war_end`, `trade_partnership`, `royal_marriage`, `vassal_loyalty`, `region_qi_shift`, `great_project_start`, `technique_dissemination`.
  - **Formula H**: ZERO money minting (`linh_thach`, `treasury`, `money`, `gold` are strictly FORBIDDEN in `world_scripted_events`).
- **L10n (`l10n_{vi,en}.world_scripted_events`)**: keyed by `branch.chronicle.id` (1 record per branch!):
  ```json
  { "text": "...", "headline": "..." }
  ```

### 2.5 Dialogue Additions -> `assets/data/npc_dialogue_lines.json`
- `dialogue_lines_add`: `{ "<verb_id>": { "<result>": { "<bucket_key>": ["VI line 1", ...] } } }`
  - Valid `<bucket_key>`: `generic`, `<band>`, `<tone>:<band>`, or `<tone>:<band>:<seniority>`.
  - `tones`: `courteous | blunt | haughty | gentle | sly | pious | wild | cold`.
  - `bands`: `hostile | cold | neutral | warm | friendly | close`.
  - `seniorities`: `senior | peer | junior`.
- `person_lines_add`: `{ "<cast_key>": { "<verb_id>": { "<result>": ["VI line 1", ...] } } }`
- `world_flag_lines_add`: list of objects:
  ```json
  {
    "id": "wfl_137_a7_slug",
    "verbs": ["greet", "news"],
    "results": ["accept"],
    "requires_flags": ["ov_act7_..."],
    "forbidden_flags": [],
    "sect_keys": [],
    "region_ids": [],
    "tones": [],
    "exclude_cast_keys": ["manh_da_vu"],
    "text": "VI dialogue line..."
  }
  ```
  - `requires_flags` MUST be non-empty.
  - `exclude_cast_keys` MUST be an array of valid `cast_key` strings (REQUIRED whenever the line names a cast member so they never gossip about themselves!).
- `bond_lines_add`: list of objects:
  ```json
  {
    "id": "bl_69_a7_slug",
    "target_cast_key": "han_tu_nguu",
    "tie_kinds": ["friend"],
    "speaker_sect_keys": ["thien_xu"],
    "verbs": ["greet", "about"],
    "results": ["accept"],
    "text": "VI dialogue line mentioning {target}..."
  }
  ```
  - Valid `tie_kinds`: `friend`, `rival`, `enmity`, `dao_lu`, `ket_nghia`, `su_do`, `master`, `disciple`, `feud`, `debt`, `favour`.
- **Supported dialogue tokens ONLY**: `{you}`, `{self}`, `{npc}`, `{player}`, `{realm}`, `{place}`, `{sect}`, `{history}`, `{rumour}`, `{target}`, `{item}`, `{amount}`, `{lesson}`, `{vocative}`, `{vocative_lead}`.
  - Avoid `{vocative_lead}{you}` double-address stutter in VI!
- **L10n (`l10n_{vi,en}.npc_dialogue_lines`)**: uses parallel top-level sections matching `assets/data/l10n/{vi,en}/npc_dialogue_lines.json` (NOT inside `records`):
  ```json
  {
    "lines": { "<verb_id>": { "<result>": { "<bucket_key>": ["..."] } } },
    "person_lines": { "<cast_key>": { "<verb_id>": { "<result>": ["..."] } } },
    "world_flag_lines": [ { "id": "wfl_137_...", "...": "...", "text": "..." } ],
    "bond_lines": [ { "id": "bl_69_...", "...": "...", "text": "..." } ]
  }
  ```
  - All keys, array lengths, `id`s, and filter metadata in `l10n_vi` and `l10n_en` MUST mirror the base additions 1:1.

### 2.6 `world_names_add` -> `assets/data/world_names.json`
- Subset of keys: `surnames`, `given_male`, `given_female`, `sect_first`, `sect_suffix`, `regions`, `place_words`, `traits` -> `list[str]`.
- **NO sidecar L10n overlay** (shared Vietnamese/Hán-Việt proper-name pools).
- Every entry must be unique (not in live `world_names.json`, no duplicates within/across packs), non-empty, UTF-8 NFC, zero Hanzi.

### 2.7 `place_lore_deepen` -> `assets/data/world_place_lore.json` + `l10n/{vi,en}/world_place_lore.json`
- Array of bilingual place-lore upgrade records (self-contained; merger updates base EN `look`/`lore`/`history` while **strictly preserving** existing `special`, `levels`, `projects`, `new` keys, and writes VI/EN records to `l10n/{vi,en}/world_place_lore.json`):
  ```json
  {
    "place_id": "12",
    "name": "Hàn Tân Thành",
    "look_vi": "Vietnamese visual description (MUST differ from look_en)...",
    "lore_vi": "Vietnamese lore & local sect/spirit-vein identity...",
    "history_vi": "Vietnamese historical note...",
    "look_en": "English visual description (MUST differ from look_vi; zero bare HV realms)...",
    "lore_en": "English lore & local sect/spirit-vein identity...",
    "history_en": "English historical note..."
  }
  ```
- **Hard rules**:
  - `place_id` (string) MUST exist in live `assets/data/world_place_lore.json["places"]` and must be unique across Wave 2 packs (Batch A = Regions 1..10, Batch B = Regions 11..20).
  - All 6 fields (`look_vi`, `lore_vi`, `history_vi`, `look_en`, `lore_en`, `history_en`) MUST be non-empty strings.
  - `look_vi.strip() != look_en.strip()` and `lore_vi.strip() != lore_en.strip()` (enforces genuine VI/EN bilingual translation).
  - Glossary C1–C10, zero `"Kim Đan"`, zero bare Hán-Việt realms in EN, zero `"secret realm"`, zero Hanzi, zero printf.

### 2.8 `regional_rumours_add` -> `assets/data/npc_dialogue_lines.json:regional_rumours` + `l10n/{vi,en}/npc_dialogue_lines.json`
- Array of objects (VI base):
  ```json
  {
    "id": "rr_81_r01_frost_watch",
    "region_id": 1,
    "sect_key": "tung_dao",
    "place_cid": 55,
    "story_id": "",
    "requires_flags": ["ov_act7_era_1303_iron_frost_famine"],
    "forbidden_flags": [],
    "text": "VI lowercase rumour clause interpolated into {rumour}..."
  }
  ```
- **Hard rules**:
  - Unique `id` (`rr_81_*`..`rr_120_*`, not colliding with live `regional_rumours` IDs).
  - `region_id` integer in `1..20`; optional `sect_key` (valid sect key or `""`); optional `place_cid` (valid place continent ID or `0`/`null`); optional `story_id` (valid story ID or `""`).
  - Matching entries in `l10n_vi.npc_dialogue_lines.regional_rumours` and `l10n_en.npc_dialogue_lines.regional_rumours` keyed by `id` with non-empty `text` (valid dialogue tokens only, VI/EN parity).

### 2.9 `cast_life_scenarios_add` -> `assets/data/cast_life_events.json:scenarios` + `l10n/{vi,en}/cast_life_events.json`
- Array of autonomous living-cast scenarios (matching `src/gameplay/world/cast_life_engine.gd`):
  ```json
  {
    "id": "cl_a7_01",
    "category": "bond",
    "year_min": 1220,
    "year_max": 1350,
    "cooldown_seasons": 16,
    "max_fires": 1,
    "requires_flags": ["ov_act7_night_rain_tribunal"],
    "forbidden_flags": ["cl_a7_01_done"],
    "requires_sect_war": false,
    "requires_market_shock": false,
    "same_region": false,
    "regions": [],
    "actors": [
      { "slot": "a", "cast_keys": ["manh_luu_ly"] },
      { "slot": "b", "cast_keys": ["manh_da_vu", "le_tieu_hon"] }
    ],
    "outcomes": [
      {
        "id": "rain_parley",
        "weight": 100,
        "headline_vi": "Tiêu Đề VI Tại {place}",
        "headline_en": "EN Headline at {place}",
        "text_vi": "Tại {place}, {a} cùng {b}...",
        "text_en": "At {place}, {a} and {b}...",
        "ties_add": [{ "a_idx": 0, "b_idx": 1, "kind": "rival", "delta": 20, "deed": true }],
        "set_world_flags": ["cl_a7_01_done"]
      }
    ]
  }
  ```
- **Hard rules**:
  - Unique `id` (`cl_a7_01..20`); `category` in `{"bond", "cultivation", "expedition", "war"}`; `year_min <= year_max`; non-empty `actors` (valid `cast_keys`, valid `sects`, valid `traits_any`) and non-empty `outcomes`.
  - Allowed tokens ONLY: `{a}`, `{b}`, `{c}`, `{sect_a}`, `{sect_b}`, `{place}` (with VI/EN token parity).
  - Allowed outcome mutation keys: `ties_add`, `grant_traits`, `grant_gear`, `sect_relations`, `market_shock`, `set_world_flags`, `clear_world_flags`. **Formula H**: ZERO money minting (`linh_thach`, `treasury`, `money`, `gold` forbidden).
  - Merger automatically registers any new actor `cast_keys` into `cast_life_events.json["featured_cast"]` and generates `l10n/{vi,en}/cast_life_events.json:records["scenario.<sc.id>.<outcome.id>"] = {"headline", "text"}`.

---

## 3. Hard QA Checklist (Enforced by `check_act7_packs.py`)

1. **`events_budgets.json` Limits**:
   - `2 <= len(choices) <= 4` on every event.
   - `len(always) <= 3`, `len(success.effects) <= 3`, `len(failure.effects) <= 3`.
   - `len(title) <= 80`, `len(choice.label) <= 80`, `len(text) <= 900`, `len(log) <= 900`, `len(outcome.text) <= 900` — enforced on **BOTH VI & EN**.
   - `stat` check `difficulty` in `5..95`, `stat` in `{ngo_tinh, can_cot, than_hon, khi_van, dao_tam, mi_luc}`.
   - ZERO `co_duyen_effects` (`breakthrough_pill`, `plan_herb`, `talisman:pha_canh`).
   - ZERO `player_only_effects` on `npc_capable: true` events.
   - Positive `linh_thach` effects must use a valid `source` in `{commons, stash, victim, sect, other_purse}` (Formula H conservation).
   - At least 1 unconditionally open, zero-cost (`linh_thach >= 0`) choice on every event.
2. **`combat` Check Schema** (`event_data_validator.gd` + `event_validator.gd`):
   - `check.type == "combat"` allows keys: `type`, `enemy` (`"event_npc"` or `"other"`), `situation` (`"foreseen"` | `"ambush"` | `"blind"`), `mercy_allowed` (bool), `no_heal` (bool).
   - Must have a bound opponent (`npc.mode != "none"` or story `scopes.other`), and MUST define both non-empty `success.text` and non-empty `failure.text`.
   - Do NOT attach terrain/biome/weather `ground_tags` (`no-environment-conditions`).
3. **`visible_when_locked: true` Contract #4** (`event_data_validator.gd` + `special_branch_choices_test.gd`):
   - MUST have non-empty `show_conditions` object.
   - `lock_hint_vi` and `lock_hint_en` MUST always come as a pair (both non-empty strings, `<= 120` chars, **exact `hint.count(':') == 1`**, e.g. `"Cần: ..."` / `"Requires: ..."`).
   - Paired `lock_hint_vi` / `lock_hint_en` are **MANDATORY** whenever `show_conditions` contains any opaque predicate: `has_flag`, `person_alive`, `var_cmp`, or any `not` whose child is NOT `sect_at_war`.
   - NEVER use `visible_when_locked: true` on `npc_capable: true` events.
   - NEVER include runtime-only keys (`locked`, `_lock_stamped`, `special_branch`, `lock_reason_vi`, `lock_reason_en`, `unlock_reason_vi`, `unlock_reason_en`).
4. **Story Graph Zero-Dead-End / Zero-Softlock Proof**:
   - Choice-condition-aware DFS from stage 0 verifies every reachable stage has a valid unconditionally available progression path to `story_end` on both `success` and `failure`, zero dangling `event_id`/`stage`/`schedule_followup`/`story_start` targets, and zero unreachable stages.
5. **Glossary & L10n CI Parity**:
   - ZERO `"Kim Đan"` / `"Kim Dan"` anywhere (use `Kết Đan` / `Core Formation`).
   - ZERO bare Hán-Việt realms in EN text (`Luyện Khí`, `Trúc Cơ`, `Kết Đan`, `Kim Đan`, `Nguyên Anh`, `Hóa Thần`). Canonical EN realms: `Qi Refining`, `Foundation Establishment`, `Core Formation`, `Nascent Soul`, `Deity Transformation`.
   - ZERO Glossary C1–C10 collisions (e.g., no `"secret realm"` -> use `"Secret Domain"` / `"Bí Cảnh"`; no `"Đan Điền"` -> use `"Đạo Nguyên"`; no `"Meridian Map"` / `"Kinh Mạch Đồ"` -> use `"Đạo Đồ"`; no unaccented Hán-Việt like `linh thach`, `tam ma`, `canh gioi`, `huyet`).
   - ZERO printf specifiers (`%s`, `%d`, `%f`, `%.1f`, etc.).
   - ZERO CJK/Hanzi (`\u4e00-\u9fff`) in VI or EN text.
   - 100% VI/EN parity and valid `{tokens}` only.
6. **No Environment Conditions & No Spatial/Multi-Fighter Fight Rules**:
   - Zero terrain/biome/weather/time-of-day mechanical conditions in combat choices or fight rules (`no-environment-conditions`).
   - Zero spatial/position (`at range`, `knock back`, `rooted`, `pinned`, `field pieces`, `zone`, `spreads to nearby foe`) or multi-fighter (`allies`, `all foes`, `every foe`, `outnumbered`, `surrounded`) rules in combat choices (`no-spatial-fight`).


---

## Wave 6 Addendum — `place_history_backfill`

For pre-Act-VII showcase landmarks that already have authored bilingual `look` and `lore` (the `62` places in `_wave6_targets.json:showcase_places_missing_history`), use the top-level array `"place_history_backfill"` so the merger adds **ONLY `history`** (updating base `world_place_lore.json`, `l10n/vi/world_place_lore.json`, and `l10n/en/world_place_lore.json`) while preserving existing `look`, `lore`, `name`, `special`, `levels`, `projects`, and `new` verbatim:

```json
"place_history_backfill": [
  {
    "place_id": "55",
    "name": "Quy Điểu Trấn",
    "history_vi": ">= 50 chars Vietnamese historical memory...",
    "history_en": ">= 50 chars English historical memory (distinct from VI, zero bare HV realms, zero Hanzi/printf)..."
  }
]
```

Anti-boilerplate rules match `place_lore_deepen`: `history_vi != history_en`, both `>= 50` chars (`<= 1800`), zero duplicate strings, and `< 6` occurrences of any 4-word opener within one pack.
