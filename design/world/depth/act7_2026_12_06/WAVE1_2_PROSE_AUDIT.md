# Act VII Wave 1–2 Editorial Prose & Quality Audit

**Scope:** All 12 merged Wave 1 + Wave 2 packs (`46` stories / `186` story events, `56` pulses, `114` hooks, `42` quests, `36` scripted world events / `108` branches, `20` CastLife scenarios, `240` generic dialogue lines, `120` `person_lines`, `50` `world_flag_lines`, `36` `bond_lines`, `40` `regional_rumours`, `200` deepened bilingual places).
**Verdict:** Mechanically spotless (`0` validator/L10n CI errors, `204/204` SWEs fired, `PROBE VERDICT: PASS`, `240/240` zero-gap seasons) with strong *Phàm Nhân Tu Tiên* atmosphere across lanes. Below are **6 concrete, high-leverage editorial & balance polish targets** surfaced for Wave 4.

---

## 1. Write-Only Story Tracking Variables (`46/46` Stories — High Impact)

- **Observation:** Every Wave 1 and Wave 2 story (`story_a7e_01..12`, `story_a7o_01..12`, `story_a7m_01..06`, `story_a7w_01..16`) defines a story-scoped counter (`stance`, `proof`, `clarity`, `charter`, `flame`, `heir`, etc.) and increments it via `var_add`, yet **none** of the 46 stories reads that counter back via `var_cmp` or `{var:<name>}` in a stage condition or climax choice.
- **Impact:** Early-stage investigative/diplomatic wins accumulate cleanly in state without unlocking a visible culmination branch at Stage 4/5.
- **Wave 4 Recommendation:** Add a `var_cmp` (`>= 3` or `>= 4`) `visible_when_locked: true` capstone option (with paired `lock_hint_vi`/`lock_hint_en`) to the final stage of flagship arcs (e.g., `story_a7e_01/03/05/06`, `story_a7o_07..12`, `story_a7w_13..16`) so thorough preparation visibly changes the climax.

## 2. Way-Trial Reward Motif Repetition (`pack_act7_w2_way_trials.json`)

- **Observation:** In `story_a7w_01..12`, the EN phrasing `"jade slip"` appears **23 times** across final-stage outcomes (`"awards you a <Way> Dao jade slip"` / `"bestows a <Way> Dao jade slip"`), mirroring the `{"type": "treasure", "treasure": "dao_slip"}` effect too literally. Minor EN gesture repetition also clusters around `"nods warmly"` (`4×`), `"back two/three paces"` (`5×`), and `"Dao Source"` (`8×`).
- **Wave 4 Recommendation:** Keep the `dao_slip` mechanical grant, but vary the in-fiction vessel in prose (a carved wind-stone, an inked ledger margin, a cracked bronze tally, a singed willow switch, a salt-cured crane pinion) and swap repetitive `"nods warmly"` beats for character-specific physical tells.

## 3. Repeatable `tree_point` Economy Audit (`52` Grants Across W1+W2)

- **Observation:** `tree_point` appears **52 times** across W1+W2 event packs: `17` in `pack_act7_loop_and_hooks.json`, `18` in `pack_act7_w2_way_trials.json`, `10` in `pack_act7_endgame_antagonists.json`, `4` in `pack_act7_w2_deep_loops.json`, `2` in `pack_act7_w2_final_middle_sects.json`, and `1` in `pack_act7_origins_middle_sects.json`.
- **Risk:** Story grants (`once_per_world: true`) are naturally capped, but any repeatable pulse or hook in `events_templates.json` / `events_hooks.json` granting `tree_point` without `once_per_life: true` can slowly over-inflate Đạo Đồ point totals over a 100-year run.
- **Wave 4 Recommendation:** Verify every `tree_point` grant in `pack_act7_loop_and_hooks.json` and `pack_act7_w2_deep_loops.json` carries `once_per_life: true` (or swap repeatable non-milestone pulses to `tu_vi` / `tam_ma` / `material`).

## 4. EN Prose Polish Targets Across Dialogue, Quests & Hooks

- **Mechanical Parentheticals in Hook Prose (`pack_act7_loop_and_hooks.json`):** Several hooks (`ev_a7h_61`, `ev_a7h_71`, etc.) embed `"{other} ({other_realm})"` or `"{npc} ({npc_realm})"` inline in narrative text, which reads slightly like a debug tag rather than classical cultivation prose. *Fix:* weave realm organically (`"the {other_realm} cultivator {other}"`) or drop the parenthetical where the speaker card already displays realm.
- **Terse Quest Offer Openers (`pack_act7_late_era_and_quests.json`, `pack_act7_w2_castlife_and_quests.json`):** Early quest offers (`qt_a7_01..03`: `"{offerer} asks you to head to {target_place} and defeat..."`) are mechanically clear but drier than the rich SWE chronicles and story prose. *Fix:* add one concrete sensory stake per offer (e.g., a slashed caravan pennant, an unpaid winter levy, a cracked ward lantern) in Wave 4 polish.
- **Mixed Romanization in `world_flag_lines` (`pack_act7_dialogue_and_names.json`):** Minor inconsistency between `"Thiên Xu Sect"` (`wfl_139`) vs `"Thiên Xu Tông"` and `"Kinh Lôi Vein"` (`wfl_137`) vs `"Waking Thunder Vein"` across EN gossip lines. *Fix:* pick one consistent EN rendering per great sect/vein across `wfl_137..186` and `rr_81..120`.
- **Two-Choice Ceiling on Wave 2 Deep-Loop Hooks (`pack_act7_w2_deep_loops.json`):** All `24/24` hooks (`ev_a7h_91..114`) use strictly `2` choices (`choices={2: 24}`), whereas Wave 1 hooks vary between `2` and `3`. *Fix:* add a 3rd conditional/VWL choice (`player_has_way` or `sect_rank_min`) to 6–8 flagship Wave 2 hooks so high-realm builds feel rewarded when those hooks trigger.

## 5. Endgame `tu_vi` Reward Outliers

- **Observation:** Four once-per-world apex resolutions exceed `0.35` `budget_frac`: `st_a7e_11_4` (`[0.28, 0.38]` demonic temptation), `st_a7e_12_4` (`[0.28, 0.40]` and `[0.25, 0.35]` `Hóa Thần` duel), and `st_a7w_16_4` (`[0.30, 0.42]` post-1350 `Hóa Thần` mantle).
- **Assessment:** Appropriate for once-per-world `Hóa Thần` capstones (`budget_mult: 3.0`), though `st_a7e_11_4`'s `Nguyên Anh` demonic shortcut (`0.38`) could be tightened to `[0.24, 0.32]` if late-game pacing feels too fast during playtesting.

## 6. Standout Strengths to Preserve in Waves 3–4

- **Wave 2 Deepened Places (`pack_act7_w2_places_a.json` & `places_b.json`, `200` places):** Zero short entries (`look_en` avg `150–155` chars, `history_en` avg `244–253` chars), `0` duplicate strings, `max <= 2` repeated 4-word EN openers across 200 entries, and rich canon-faithful dates/founders.
- **Middle-Sect Groundedness (`pack_act7_origins_middle_sects.json`, `pack_act7_w2_final_middle_sects.json`):** Concrete material culture (damp spirit-rice, notched copper warehouse passes, whalebone glacier pins, bronze acoustic baffles) gives middle sects distinct voices instead of generic reskins.
- **Dialogue Voice Differentiation (`pack_act7_dialogue_and_names.json`, `pack_act7_w2_voices_and_rumours.json`):** Zero `{self}`/`ta` mixing and crisp, lowercase-clause `regional_rumours` (`rr_81..120`) that read naturally inside NPC gossip frames.
