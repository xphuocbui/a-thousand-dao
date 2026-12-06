# Act VII Wave 8 Adversarial Prose & Uniformity Audit

- **Auditor**: `@endgame` (Wave 9A deliverable)
- **Scope**: All **4** Wave 8 content packs (`pack_act7_w8_frontier_rivals.json`, `pack_act7_w8_apex_loops.json`, `pack_act7_w8_voices_411_rumours_200.json`, `pack_act7_w8_apex_castlife_quests.json`) plus all Wave 8 uniformity upgrades re-merged across `pack_act7_endgame_antagonists.json`, `pack_act7_w2_way_trials.json`, `pack_act7_origins_middle_sects.json`, `pack_act7_w2_final_middle_sects.json`, `pack_act7_w2_deep_loops.json`, `pack_act7_late_era_and_quests.json`, and `pack_act7_w2_castlife_and_quests.json`.
- **Overall Verdict**: **SHIP-READY — `0` HARD ERRORS, `100.0%` STRUCTURAL UNIFORMITY ACHIEVED.**
  - `0` Hanzi/CJK characters, `0` printf specifiers (`%s`/`%d`), `0` `"Kim Đan"`, `0` `"secret realm"`, `0` `"Đan Điền"`, `0` bare Hán-Việt realms in EN.
  - `0` translated-sect EN romanization errors, `0` `({*_realm})` parentheticals, `0` repeatable `tree_point` grants, `0` spatial/terrain combat regressions, `0` mid-sentence EN `{vocative_lead}` hits, `0` VI cliché hits.
  - Only **1** tiny benign footing phrase (`"back two steps"` in `pack_act7_w8_frontier_rivals.json → st_a7r_08_3.choices[0].failure.text`) across all 4 Wave 8 packs.

---

## Wave 8 Pack Scorecard

| Pack | Volume | Hard Errors | Soft Hits | Editorial Notes |
|---|---|---|---|---|
| `pack_act7_w8_frontier_rivals.json` | 12 stories (`story_a7r_01..12`), 48 events | 0 | 1 (`st_a7r_08_3` `"back two steps"`) | Clean 4/4/4 realm balance (`Kết Đan` / `Nguyên Anh` / `Hóa Thần`), `24` combat checks, `36` VWL incl. `12/12` `var_cmp` capstones, all `6/6` `ov_act7_w8_*` flags `scope: "world"` |
| `pack_act7_w8_apex_loops.json` | 12 pulses (`ev_a7p_97..108`), 10 hooks (`ev_a7h_175..184`) | 0 | 0 | `100%` 3-choice structure, `0` repeatable `tree_point`, `0` `({*_realm})` parens, all `6/6` W8 flags reacted |
| `pack_act7_w8_voices_411_rumours_200.json` | +80 PL, +20 WFL, +20 BL, +40 RR | 0 | 0 | Lifts `person_lines` to `411`, `world_flag_lines` to `266`, `bond_lines` to `176`, and `regional_rumours` to `200` (exact `10`/region × `20/20`); `0` mixed romanization, `0` mid-sentence EN `{vocative_lead}` |
| `pack_act7_w8_apex_castlife_quests.json` | +12 CastLife (`cl_a7_61..72`), +16 Quests (`qt_a7_85..100`) | 0 | 0 | Zero money minting, `100%` 2-offer variants, all boon weights `<= 8.0`, hits exact `100` Act VII quests (`166` total) |

---

## Campaign-Wide Uniformity Verification (Live Post-Wave 8)

- **Story `var_cmp` Capstones**: **`104 / 104` (`100.0%`)** of all Act VII stories (`story_a7*`) carry a Contract #4 `visible_when_locked: true` `var_cmp` climax capstone with paired `lock_hint_vi`/`lock_hint_en`.
- **Explicit Sect Story Coverage**: **`50 / 50` (`100.0%`)** active sects explicitly represented directly inside `assets/data/events_stories.json`.
- **Quest 2-Offer Uniformity**: **`100 / 100` (`100.0%`)** Act VII quests (`qt_a7_01..100`) ship `>= 2` distinct VI/EN `offer_text` variants.
- **Regional Rumours Parity**: **`200 / 200`** across **`20 / 20`** regions (exact `min=10, max=10` per region).
- **Continent Place Lore**: **`1,494 / 1,494` (`100.0%`)** bilingual VI/EN across **all three fields** (`look`, `lore`, `history`).
- **Regression Suite Lockdown**: All final Wave 9A invariants (including `804+` verb lines with `0` single-line buckets, `451+` `person_lines`, `228+` SWEs, `769+` hooks, and `1,494/1,494` `look`/`lore`/`history`) are now strictly enforced in `tests/unit/events/act7_content_and_combat_events_test.gd` and `tests/unit/events/cast_dao_awakening_stories_test.gd`.
