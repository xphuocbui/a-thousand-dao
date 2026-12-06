# Act VII Waves 5–7 Adversarial Prose & Quality Audit

- **Auditor**: `@endgame` (Wave 8 deliverable)
- **Scope**: All **14** Wave 5, Wave 6, and Wave 7 packs (`pack_act7_w5_places_shard1..4.json` [358 final places], `pack_act7_w6_fallen_sects_tournaments.json`, `pack_act7_w6_minor4_and_landmarks62.json`, `pack_act7_w6_craft_beast_abode_loops.json`, `pack_act7_w6_voices_and_rumours.json`, `pack_act7_w6_castlife_and_quests.json`, `pack_act7_w7_way_trials_b3.json`, `pack_act7_w7_personal_sagas.json`, `pack_act7_w7_travel_combat_loops.json`, `pack_act7_w7_voices_and_verbs.json`, `pack_act7_w7_swes_castlife_quests.json`), plus cross-wave checks against live `assets/data/`.
- **Overall Verdict**: **EXCEPTIONAL QUALITY — `0` HARD ERRORS ACROSS ALL 14 PACKS.**
  - `0` Hanzi/CJK characters, `0` printf specifiers (`%s`/`%d`), `0` `"Kim Đan"`, `0` `"secret realm"`, `0` `"Đan Điền"`, `0` bare Hán-Việt realms in EN.
  - `0` spatial/terrain combat regressions, `0` `({*_realm})` parentheticals, `0` repeatable Act VII `tree_point` grants, `0` EN parentheticals in places, `0` short place fields (`<70` chars on places / `<120` chars on landmark histories).
  - `0` real `{self}`/`ta` mixing (`2` regex hits verified as grammatical `"người ta"`), `0` true mid-sentence EN `{vocative_lead}` hits (all `120` non-index-0 occurrences sit cleanly after sentence-ending punctuation `. `).

---

## Domain-by-Domain Scorecard (Waves 5–7)

| Wave & Domain | Volume Audited | Hard Errors | Highlight Metrics |
|---|---|---|---|
| **Wave 5 Final 358 Places** (`shard1..4`) | 358 places (2,148 fields) | 0 | Completes `1,494 / 1,494` bilingual `look` & `lore`; max 4-word opener across 358 places: `look_en=2`, `history_en=1` (100% unique!), `look_vi=6` (`"ngôi làng ven sông"`) |
| **Wave 6 Landmark Histories** (`place_history_backfill`) | 62 showcase landmarks | 0 | Completes `1,494 / 1,494` (`100.0%`) across ALL 3 fields `look`, `lore`, `history`; `history_en` max 4-word opener = `1` (`62/62` unique!); 1 minor `"Ice Heart"` romanization slip (`1401`) |
| **Wave 6–7 Stories** (Fallen Sects, Tournaments, Minor-4, Batch-3 Way Trials, Personal Sagas) | 34 stories, 136 events | 0 | `77` real combat checks, `100%` `var_cmp` capstones on all W6+W7 stories, rich tactile vessels, only 2 minor `"back three paces"` lines across 136 events |
| **Wave 6–7 Pulses & Hooks** (`ev_a7p_57..96`, `ev_a7h_115..174`) | 40 pulses, 60 hooks | 0 | `42` combat checks, `100%` 3-choice structure, `0` repeatable `tree_point`, `0` `({*_realm})` parens, `100%` W6+W7 flag reactivity |
| **Wave 6–7 Voices, Verbs & Rumours** (`person_lines` 211→331, `dialogue_lines` 530→770, `WFL` 198→246, `BL` 116→156, `RR` 120→160) | +120 PL, +240 verbs, +48 WFL, +40 BL, +40 RR | 0 | 100% Tier A living cast voiced; `0` mixed EN sect romanization; `0` mid-sentence EN `{vocative_lead}`; only `34` of `402` verb buckets still sit at `count == 1` |
| **Wave 6–7 SWEs, CastLife & Quests** (`swe_a7_37..48`, `cl_a7_27..60`, `qt_a7_49..84`) | +12 SWEs, +34 CastLife, +36 Quests | 0 | `216/216` SWEs firing in 150y probe (`0` skipped), `23` Act VII CastLife firing organically (`0` money minting), `100%` 2-offer variants on all W6+W7 quests |
| **Continent-Wide Place Lore** (All 1,494 live places) | 1,494 places (8,964 fields) | 0 | Global 4-word opener maxima across entire continent: `look_vi=9`, `look_en=9`, `history_en=3` — extraordinary editorial diversity |

---

## Prioritized Polish Targets for Wave 9 Final Hardening

### 1. [HIGH PRIORITY — REGRESSION LOCKDOWN] Upgrade `tests/unit/events/act7_content_and_combat_events_test.gd` Floors to Final Post-Wave-8 Totals
- **Observation**: `act7_content_and_combat_events_test.gd` currently locks Wave 5 lower-bound floors (`stories >= 234`, `events >= 677`, `pulses >= 88`, `hooks >= 687`, `quests >= 114`, `SWEs >= 204`, `CastLife >= 86`, `verb lines >= 530`, `PL >= 211`, `WFL >= 198`, `BL >= 116`, `RR >= 120`, `bilingual_history >= 1432`, `var_cmp >= 24`).
- **Wave 9 Action**: After Wave 8 merges, raise every regression floor to the full post-Wave-8/9 campaign invariants:
  - `stories >= 280`, `story_events >= 861`, `pulse_templates >= 140`, `hook_templates >= 757`, `quest_templates >= 166`, `scripted_world_events >= 216`, `cast_life_scenarios >= 132`, `dialogue_verb_lines >= 770` (`804` if Target #2 runs), `person_lines >= 411`, `world_flag_lines >= 266`, `bond_lines >= 176`, `regional_rumours >= 200` (`10`/region × `20/20`).
  - Tighten `world_place_lore` history assertion from `>= 1,432` to exact **`1,494 / 1,494` (`100.0%` across `look`, `lore`, AND `history`)**!
  - Add explicit regression assertions verifying **`100%` `var_cmp` Contract #4 capstone coverage across all Act VII stories**, **`100%` 2-variant `offer_text` coverage across all `qt_a7_*` quests**, and **`50/50` explicit sect story coverage directly inside `events_stories.json`**!

### 2. [MEDIUM PRIORITY] Close the Final `34` Single-Line Generic Dialogue Verb Buckets (`770 → 804`)
- **Observation**: Wave 7's `+240` verb lines slashed thin buckets down dramatically: out of `402` generic dialogue buckets across `36/36` verbs, `368` now have `2+` lines and only **`34` buckets still sit at `count == 1`**.
- **Wave 9 Action**: Author `+34` targeted lines across those exact `34` remaining `count == 1` buckets so **100% of generic dialogue buckets across all 36/36 verbs have `>= 2` lines** (eliminating verbatim single-line repetition everywhere).

### 3. [LOW PRIORITY — 1-LINE ROMANIZATION FIX] Unify `"Ice Heart"` → `"Băng Tâm"` in Landmark `1401` (`Phí Sa Thang`)
- **Location**: `pack_act7_w6_minor4_and_landmarks62.json`, `place_history_backfill[24]` (`place_id: "1401"`, `Phí Sa Thang`):
  > `"...now holds a tense truce beneath Băng Tâm Các cairns, doubling as a midsummer heat trial for Ice Heart sword novices."`
- **Wave 9 Action**: Replace `"Ice Heart"` with `"Băng Tâm"` so EN sect naming is `100.0%` canonical Hán-Việt across all 1,494 place histories.

### 4. [LOW PRIORITY — 3-LINE MOTIF CLEANUP] Polish Final 3 Residual Cliché Phrases Across Waves 6–7
- `pack_act7_w6_minor4_and_landmarks62.json` → `st_a7m_07_3.choices[0].failure.text` (EN): `"back three paces"` → tactile footing tell.
- `pack_act7_w7_personal_sagas.json` → `st_a7p_03_3.choices[0].failure.text` (EN): `"back three paces"` → tactile footing tell.
- `pack_act7_w7_voices_and_verbs.json` → `person_lines.thien_thua_cu.news.accept[0]` (VI): `"ngọc giản"` → concrete Thiên Xu ledger/seal vessel (`sổ đồng` / `thẻ lệnh`).

### 5. [ADVISORY — DESIGN DECISION] Remaining `2` Legacy Pre-Act-VII Pulses (`don_ngo`, `dao_an_co_vat`)
- Still noted from `WAVE3_4_PROSE_AUDIT.md`: all Act VII pulses and 100% of `events_hooks.json` have `0` repeatable `tree_point` grants; only the two pre-Act-VII legacy pulses `don_ngo` and `dao_an_co_vat` remain repeatable in `assets/data/events_templates.json`. Leave untouched unless design explicitly approves modifying pre-Act-VII legacy templates.
