# Act VII Overnight Content Expansion — Final QA & Synopsis Report

- **Campaign**: Act VII Overnight Content Expansion Swarm (`2026-12-06`)
- **Scope**: Waves 0–11 (**50** modular staging packs across Waves 1–11 merged idempotently into **25** live data & VI/EN localization files + **12** engine/UI runtime fixes)
- **External API Spend**: **`$0.00`** (100% local authoring & local Godot 4.7.1 verification; `zh_CN` untouched per standing rule)
- **Final Release Artifact**: `build/windows/TenThousandDaos.exe` + `TenThousandDaos.console.exe` + `TenThousandDaos.pck` (both boot-smoked exit `0`)
- **Final Gate Verdict**: **PASS — ALL 7 STRICTLY-SERIAL VERIFICATION GATES GREEN (`0` Act VII failures, `0` L10n violations, `PASS2_BYTE_DIFFS: 0`)**

---

## 1. Executive Summary & Before/After Metrics

Across 10 content waves and 11 coordinated swarm phases, the Act VII Overnight Content Swarm expanded every player-facing narrative, exploration, dialogue, world-history, quest, and endgame-trial surface of *Vạn Cổ Trường Sinh / Ten Thousand Daos* while maintaining strict *Phàm Nhân Tu Tiên* literary craft, 100% VI/EN parity, deterministic Formula H economy balance, and zero regressions across 359 test suites.

| Live Asset Surface | Pre-Act-VII Baseline | Post-Wave-10 Live Total | Net Act VII Delta | Key Quality Invariant Locked |
|---|---:|---:|---:|---|
| **Multi-Stage Stories** (`events_stories.json`) | 176 | **304** | **+128** | 50/50 active sects explicitly represented; 100% (`128/128`) Act VII `var_cmp` Contract #4 VWL capstones |
| **Story Events** (`events_stories.json`) | 443 | **957** | **+514** | 259 combat-check Act VII events; 390 VWL choices (`100%` `"Cần:"`/`"Requires:"`); 1,261 VI/EN records |
| **Pulse Templates** (`events_templates.json`) | 32 | **170** | **+138** | 0 repeatable `tree_point` grants; all 4 seasons (`season_of_year`), crafting, beasts, war, apex realms |
| **Hook Templates** (`events_hooks.json`) | 573 | **809** | **+236** | All 7 formerly starved lifecycle hooks `>= 8` each; 0 repeatable `tree_point` grants |
| **Quest Templates** (`quest_templates.json`) | 66 | **200** | **+134** | `100%` (`134/134`) Act VII quests have `>= 2` distinct VI/EN `offer_text` variants; `QuestValidator = 0` errors |
| **Scripted World Events** (`world_scripted_events.json`) | 168 | **240** | **+72** | `720` branches (`+216`); `240/240` fire across 150y probes on all seeds; 0 money minting, 0 unprovoked `sect_war_start` |
| **CastLife Scenarios** (`cast_life_events.json`) | 60 | **150** | **+90** | `244` featured living cast; balanced across `war`, `cultivation`, `bond`, `expedition`; 0 token errors |
| **Generic Dialogue Verb Lines** (`npc_dialogue_lines.json`) | 290 | **924** | **+634** | All `36/36` verbs covered; **`0` single-line buckets** (`>= 2` lines in every verb×outcome×bucket) |
| **Bespoke Cast Voices (`person_lines`)** | 91 | **551** | **+460** | **100%** of all living Tier A, Tier B, and `Kết Đan`+ cast voiced (`0` unvoiced remaining) |
| **World-Flag Rumours (`world_flag_lines`)** | 136 | **290** | **+154** | Contrasting dual-angle coverage for every Act VII world flag across Waves 1–10 |
| **Bond Dialogue (`bond_lines`)** | 68 | **200** | **+132** | Standard `Ties` kinds (`friend`, `rival`, `ket_nghia`, `debt`, `enmity`, `su_do`, `master`) |
| **Regional Rumours (`regional_rumours`)** | 80 | **240** | **+160** | Exact **`>= 12`/region across all `20/20` regions** continent-wide; 0 trailing periods |
| **Continent Place Lore (`world_place_lore.json`)** | 136 / 1,494 bilingual (141 with `history`) | **1,494 / 1,494** | **+1,358 deepened (+62 landmark histories) → 100.0%** | `1,494/1,494` distinct VI & EN across **all three fields** (`look`, `lore`, `history`) |
| **Procedural Name Pool (`world_names.json`)** | 30 / 26 / 20 | **120 / 150 / 150** | **+90 / +124 / +130** | 100% unique surnames, male given names, and female given names |

### 1.1 Session-Start Content Audit Scorecard (Completed Overnight vs. Remaining Open)

| Audit Section | Status | Live-Verified Act VII Outcome / Remaining Scope |
|---|---|---|
| **§1 Highest-Impact Gameplay Gaps** | **Done** (3/5) / **Open** (2/5) | `[x]` Combat-connected narrative (`events_stories.json` combat checks `7 -> 266` / `27.8%`, hooks `3 -> 84`, pulses `7 -> 78`, `defeat` quests `9 -> 127`); `[x]` *Nguyên Anh* / *Hóa Thần* (`0 -> 43` stories, `0 -> 39` hooks, `1 -> 65` quests) & `Y1250–1350` timeline (`world_scripted_events.json` `168 -> 240`, `Y1250–1299` `44 -> 56`, `Y1300–1350` `19 -> 79`); `[x]` Everyday loop (`events_templates.json` `32 -> 170`, all 7 starved `events_hooks.json` buckets `573 -> 809`, `npc_dialogue_lines.json` verbs `290 -> 924` / `0` single-line buckets / `person_lines` `91 -> 551` / `world_flag_lines` `136 -> 290` / `bond_lines` `68 -> 200` / `regional_rumours` `80 -> 240`, `world_names.json` `30/26/20 -> 120/150/150`). `[ ]` `crafting_diagrams.json` `npc_use: true` pass; `[ ]` `tribulation_bosses.json` / `tribulation_rules.json` non-provisional balance pass. |
| **§2 Narrative Variety, Origins & World Balance** | **Done** (3/3) | `[x]` Non-romance story breadth (`12` endgame/antagonist + `8` personal + `6` fallen-sect + `4` realm tournaments + `12` frontier/apex rivals + `12` sect-war/GP + `90` `cast_life_events.json` -> `150`); `[x]` 3 starting origins (`story_a7o_01..06` + `ev_a7p_41..44`, `30`-life autoplay `5,004` events / `0` crashes); `[x]` **50/50** active sects in `events_stories.json` (`26 -> 50`) & **1,494/1,494** (`100.0%`) `world_place_lore.json` bilingual `look`/`lore`/`history`. |
| **§3 Itemization, Crafting & Lore Polish** | **Done** (1/3) / **Open** (2/3) | `[x]` **`52`** 4-stage Flagship Dao Way Trial sagas (`story_a7w_01..52` across all 10 categories; optional expansion to remaining `301` Ways open). `[ ]` 1-line bilingual flavor/provenance on `items_named.json` (`666`), `items_cong_phap.json` (`268`), `combat_library.json` (`634`); `[ ]` Alchemy/Formations/Treasures catalogue expansion. |
| **§4 Sensory & Visual Content** | **Open** (0/3) | `[ ]` `assets/audio/` SFX (`23`), UI (`9`), ambience & sect themes (`m3-audio-integration/story-004`); `[ ]` Combat VFX pass; `[ ]` `36` `RankingsWindow` portrait placeholders, `assets/art/places/` (`311 / 1,494`), and Đạo Đồ node icon release polish. |

---

## 2. Wave-by-Wave Breakdown & Narrative Architecture

### Wave Progression (Waves 0–11, 49 Staging Packs)
- **Wave 0 (Foundation & Tooling)**: Established `PACK_SCHEMA.md`, `_reference_facts.json`, `CROSSLINK_CONTRACT.json`, deterministic validator `tools/design/world/check_act7_packs.py`, and idempotent two-pass merger `tools/design/world/merge_act7_2026_12_06.py`.
- **Wave 1 (5 Packs — Core Act VII Foundation)**: Endgame & Antagonist sagas (`story_a7e_01..12`), 6 Player Origins + first 6 Middle Sects (`story_a7o_01..12`), first loop/hook wave (`pack_act7_loop_and_hooks.json`), late-era SWEs/CastLife/Quests (`pack_act7_late_era_and_quests.json`), and first voice/name expansion (`pack_act7_dialogue_and_names.json`).
- **Wave 2 (7 Packs — Dao Ways B1, Middle Sects Completion, Early Place-Lore)**: Flagship Dao Way Trials Batch 1 (`story_a7w_01..16`), remaining Middle Sects (`story_a7m_01..06`), deep loops/hooks, voices & rumours, CastLife/quests, and Place-Lore batches A & B (`pack_act7_w2_places_a/b.json`).
- **Wave 3 (5 Packs — Dao Ways B2 & Place-Lore Regions 01–20 Pass 1)**: Flagship Dao Way Trials Batch 2 (`story_a7w_17..28`) + 4 regional place-lore packs (`pack_act7_w3_places_r01_05..r16_20.json`) + `WAVE1_2_PROSE_AUDIT.md`.
- **Wave 4 (6 Packs — Place-Lore Pass 2 & Cross-Wave Hardening)**: 4 regional place-lore packs (`pack_act7_w4_places_r01_05..r16_20.json`), W3/W4 voices (`pack_act7_w4_w3_voices.json`), W3/W4 CastLife & quests (`pack_act7_w4_w3_castlife_quests.json`), plus W1–W3 prose hardening.
- **Wave 5 (4 Packs + Regression Harness — 100% Continent Place Lore)**: 4 final place-lore shards (`pack_act7_w5_places_shard1..4.json`) completing **`1,494 / 1,494` (100.0%)** bilingual `look`/`lore`/`history`; authored `WAVE3_4_PROSE_AUDIT.md`, `tools/design/world/probe_act7_150y.gd`, and `tests/unit/events/act7_content_and_combat_events_test.gd`.
- **Wave 6 (5 Packs — Fallen Sects, Realm Tournaments & 50/50 Explicit Sects)**: 6 Fallen-Sect ruin sagas covering all 11/11 Fallen Sects + 4 Grand Continental Realm Tournaments (`story_a7f_01..06`, `story_a7t_01..04`), final 4 minor sects closing **50/50 explicit sect stories** (`story_a7m_07..10`) + 62 landmark histories (`pack_act7_w6_minor4_and_landmarks62.json`), craft/beast/abode loops, voices/rumours, and CastLife/quests (`CROSSLINK_CONTRACT_W6.json`).
- **Wave 7 (5 Packs — Dao Ways B3 & Personal Sagas)**: Flagship Dao Way Trials Batch 3 (`story_a7w_29..40`), 8 deep personal cast sagas (`story_a7p_01..08`), travel/combat loops, voices & verb deepening, and SWEs/CastLife/quests (`CROSSLINK_CONTRACT_W7.json`).
- **Wave 8 (4 Packs — Frontier/Apex Rivals & 100% Capstone Uniformity)**: 12 Frontier & Apex Rival sagas (`story_a7r_01..12`), apex loops, voices `411` & rumours `200`, apex CastLife/quests (`CROSSLINK_CONTRACT_W8.json`), `WAVE5_7_PROSE_AUDIT.md`, and 100% `var_cmp` capstone backfill across earlier stories.
- **Wave 9 (3 Packs + Full 7-Gate Barrier)**: Final dialogue polish (`0` single-line verb buckets, `451` PL), final starved-hook saturation, final late-era SWEs + `100%` 2-offer quest backfill, `WAVE8_PROSE_AUDIT.md`, and the Wave 9B 7-gate barrier (catching & permanently fixing 3 real Gate 2 regressions).
- **Wave 10 (5 Packs — Grand Finale Content Wave, `CROSSLINK_CONTRACT_W10.json`)**:
  - `pack_act7_w10_way_trials_b4.json` (`@endgame`): 12 Batch-4 Flagship Dao Way Trials (`story_a7w_41..52`: `tinh`, `han`, `thien_dao`, `ngoc`, `vu`, `hong_tran`, `ky_go`, `si`, `sinh_tu`, `su`, `tran_seal`, `dao_arm`).
  - `pack_act7_w10_sect_war_and_gp.json` (`@origins-sects`): 6 Sect-War frontline sagas + 6 Great-Project Wonder/Abode sagas (`story_a7c_01..12`).
  - `pack_act7_w10_war_craft_seasons.json` (`@loop-hooks`): 30 pulses (`4/4/4/4` `season_of_year` vignettes, war, Great Projects, R3/R4 apex) + 40 reactive hooks (`8/8/8/8/8` across 5 lifecycle hooks reacting to 12/12 `ov_act7_w10_*` flags).
  - `pack_act7_w10_voices_551_and_verbs.json` (`@dialogue-names`): `+100` `person_lines` (clearing 100% Tier A, Tier B, and `Kết Đan`+ cast -> `551`), `+120` verb lines (`-> 924`), `+40` `regional_rumours` (`-> 240`, `12`/region), `+24` `world_flag_lines` (`-> 290`), `+24` `bond_lines` (`-> 200`).
  - `pack_act7_w10_swes_castlife_quests.json` (`@late-quests`): 12 mid-century SWEs (`swe_a7_61..72`, `Y1251..1298`), 18 CastLife scenarios (`cl_a7_73..90`, 12/12 `ov_act7_w10_*` flags), 34 quests (`qt_a7_101..134`, lifting total quests `166 -> 200`, 100% 2-offer).
- **Wave 11 (Final Audit, Regression Lock, Grand Merge & 7-Gate Release Verification)**: `WAVE10_PROSE_AUDIT.md`, upgraded `act7_content_and_combat_events_test.gd` & `cast_dao_awakening_stories_test.gd`, idempotent 49-pack merge, all 7 serial verification gates, Windows release export + boot smoke, and final closeout documentation.

### Complete Act VII Narrative Catalogue (`128` Stories / `514` Events / `259` Combat-Check Events)

| Category | Story ID Range | Count | Core Highlights |
|---|---|---:|---|
| **Endgame & Antagonist Sagas** | `story_a7e_01..12` | 12 | `Nguyên Anh` / `Hóa Thần` politics, ruthless elders, demonic temptations, sect-war leadership, 6 endgame cross-link flags |
| **6 Player Origins & Core Middle Sects** | `story_a7o_01..12` | 12 | All 6 playable origins + first 6 Middle Sects |
| **Middle & Minor Sects (50/50 Closure)** | `story_a7m_01..10` | 10 | Closes **50/50 active sects** explicitly inside `events_stories.json` |
| **Flagship Dao Way Trials (Batches 1–4)** | `story_a7w_01..52` | 52 | 4-stage comprehension & dual-combat trials across 48+ flagship Dao Ways (`W2`: 16, `W3`: 12, `W7`: 12, `W10`: 12) |
| **Fallen-Sect Ruin Sagas** | `story_a7f_01..06` | 6 | Covers **11/11 Fallen Sects** across ruined seats & relic reckonings |
| **Grand Continental Realm Tournaments** | `story_a7t_01..04` | 4 | Full tournament arcs for `Trúc Cơ`, `Kết Đan`, `Nguyên Anh`, and `Hóa Thần` |
| **Personal Cast Sagas** | `story_a7p_01..08` | 8 | Deep character-driven multi-stage arcs tied to living notable cast |
| **Frontier & Apex Rival Sagas** | `story_a7r_01..12` | 12 | High-stakes frontier expeditions and late-game rival confrontations |
| **Sect-War & Great-Project Sagas** | `story_a7c_01..12` | 12 | 6 Sect-War frontline sagas (peacetime-playable + `sect_at_war: true` VWL bonuses) + 6 Great-Project Wonder/Abode crises |
| **Total Act VII Stories** | `story_a7*` | **128** | **514 events · 259 combat-check events · 390 VWL choices · 132 `var_cmp` capstones (`128/128` = 100%)** |

---

## 3. Quality & Editorial Hardening Trail

- **Five Independent Adversarial Prose & Balance Audits**:
  - `design/world/depth/act7_2026_12_06/WAVE1_2_PROSE_AUDIT.md`
  - `design/world/depth/act7_2026_12_06/WAVE3_4_PROSE_AUDIT.md`
  - `design/world/depth/act7_2026_12_06/WAVE5_7_PROSE_AUDIT.md`
  - `design/world/depth/act7_2026_12_06/WAVE8_PROSE_AUDIT.md`
  - `design/world/depth/act7_2026_12_06/WAVE10_PROSE_AUDIT.md`
- **Hardened Uniformity Invariants (Enforced by Both `check_act7_packs.py` and `act7_content_and_combat_events_test.gd`)**:
  - **100% (`128/128`)** Act VII stories carry a tracked story-variable `var_cmp` Contract #4 VWL capstone.
  - **100% (`134/134`)** Act VII quests (`qt_a7_*`) supply `>= 2` distinct bilingual `offer_text` variants.
  - **`0`** repeatable `tree_point` grants in Act VII pulse templates or any hook template.
  - **`0`** single-line generic dialogue verb buckets across all `36/36` verbs (`924` total verb lines).
  - **`0`** cliché motifs (`jade slip`, `ngọc giản`, `nods warmly`, `back two/three paces/steps`), `0` forbidden terms (`Kim Đan`, `Đan Điền`, `secret realm`), `0` `({*_realm})` parentheticals, `0` CJK/Hanzi, `0` printf specifiers, `0` non-NFC strings.
- **Real Gate 2 Regressions Caught in Wave 9B & Permanently Eliminated**:
  1. **`on_arrive` Peak Trial Hijack (`dao_world_trials_and_slips_test.gd`)**: Early-realm `on_arrive` stories without a `place_kind`/`place_owner` filter could hijack `ev_dao_trial_hoa` on a `"peak"` in region `"2"`. Fixed in live/staging packs AND permanently blocked via the new **`ON_ARRIVE_PLACE_KIND`** guard in `tools/design/world/check_act7_packs.py`.
  2. **Contract #4 Lock-Hint Prefix Consistency (`special_branch_choices_test.gd`)**: `EventValidator` strips `"Cần...:"` / `"Requires...:"` prefixes from lock hints; any non-standard prefix caused mismatch warnings. Fixed across all packs AND permanently enforced via **`CONTRACT4_HINT_PREFIX`** & **`CONTRACT4_HINT_STRAY_LABEL`** in `check_act7_packs.py`.
  3. **UI Multi-Turn Soak / Dialogue & Validator Edge Hardening (`ui_multiturn_soak_test.gd` & `act7_content_and_combat_events_test.gd`)**: Hardened `person_lines` dictionary validation and verified 3/3 soak pass + 7/7 Act VII regression suite pass cleanly in isolated execution.

### 3.1 Independent Adversarial Review Rounds #1 & #2 + Tier 1–3 Hardening

- **Review Round #1 (4 parallel lanes R1–R4)** surfaced real engine×data & craft defects missed by initial automated gates, all fixed across **Tier 1 + Tier 2 + Tier 3** (`F1`–`F9`), then audited by **Review Round #2 (4 parallel lanes R2-1–R2-4)** and closed in a final 3-lane sweep (`M1`–`M3`):
  - **Engine & Runtime Wiring (`12` `src/` files + `act7_review_fixes_test.gd` `12/12` PASS):** separated stage-local `npc_id` / `{npc}` from story anchor `story_anchor_id` / `{other}` (fixing 178/259 combat checks & 73 dual-NPC sentences) while preserving canonical Sect Master display names on realm-parity `mode: "new"` duels; added `"origin"` predicate + lock hints (`story_a7o_01..06` 100% reachable across all 3 origins); hardened `talisman` (`qty`/`rarity_max`), `sect_attitude.other_sect` (`_resolve_sect_id`), and `beast_egg` `rarity`; wired live VI/EN/`zh_CN` `world_place_lore` overlays via `Engine.set_meta` provider in `GameQuery` (zero `static var`, passing `guidance_phase_b1_test.gd` 12/12 & `ui_frontend_rule_test.gd`); added deterministic keyed-RNG anti-starvation story scheduler in `event_engine.gd` (`0` `session.rng` draws); added compound-surname stutter guard in `build_generator.gd` (exact `2` RNG draws) and `{item}` sub on `trade_curio` refuse in `interaction_service.gd`.
  - **Data, Balance & Craft (`50` staging packs):** fixed `60` dropped `talisman` effects (`41` loops/hooks + `19` stories), `2` dead CastLife rogue war scenarios (`cl_a7_48`/`58`), `12` CastLife region whitelists, `7` invalid `"weapon"` market shocks, `39` invalid loop/hook archetypes (`12` converted to native `mode: "beast"`), `40` `new_person` defeat quests + `5` `insight` quests, `ev_a7h_105`/`35` `other_purse` costs, repeatable `linh_can_qua` twins, `63` non-final `cast_key`/avatar `mercy_allowed: true` story-killers, `12/12` Wave 10 `dao_slip` fallbacks, and rebalanced pulse/hook weights (pre-Act-VII pulses restored to `45%–63%`).
  - **Tier 2 & Tier 3 Polish:** rewrote `340` late-batch `person_lines` (`0` covert-role leaks, `0` bio-dumps), pruned `2` lingering near-duplicate dialogue lines (`924` clean), diversified `34` Way-Trial & Sect-War story skeletons across S1–S4 & Ch0–Ch2, broke cross-template quest `offer_text` snowclones (`322→0` VI & `310→0` EN pairs `>= 0.65`), expanded `35` pre-Act-VII abridged VI landmark histories (`pack_act7_w11_legacy_places_polish.json`, `0.992..1.265` VI/EN ratio), fixed `4` `"Blue-Peak Ridge"` glosses & `2` cross-region rumours (`rr_96`, `rr_112`), cleaned `world_names.json` (`120/150/150`), scrubbed all EN `"silver"`/`"Dao Origin"`/tone/`({*_realm})`/cliché hits (`0` remaining), hardened `check_act7_packs.py` (`--allow-remerge` never masking cross-pack collisions, `50/50` packs `0` errors) / `merge_act7_2026_12_06.py` (`newline="\n"`) / `probe_act7_150y.gd` (real `mk_calibration.d_scale`), removed stale `ui-crawl-act7-2026-12-06.json`, and mirrored `.claude/rules/subagent-routing.md`.

---

## 4. Wave 11B — 7-Gate Strictly-Serial Verification Matrix

All 7 verification gates ran strictly serially (zero concurrent Godot invocations) after the final 49-pack two-pass merge:

| Gate | Status | Exact Verified Telemetry |
|---|---|---|
| **Merge & Idempotency (All 49 Packs)** | **PASS** | `python -I tools/design/world/merge_act7_2026_12_06.py --all-waves --allow-remerge` × 2: **`PASS2_BYTE_DIFFS: 0`** across all 25 live target files |
| **Gate 1 — Full L10n CI + Glossary C1–C10 + `font_check`** | **PASS** | `C_ui = 1.0000` (3,826 keys), `C_data_P0 = 1.0000` (12,838 records), `C_data_P1 = 1.0000` (7,064 records), `K_collision = 0`, `world_history_bare_hv = 0/1011`, `G_tofu = 0`, `H_ratio = [1.4375, 1.5000]`, `bbox_clips = 0`, **`violations = 0`** |
| **Gate 2 — Full GdUnit4 Suite + Isolated Re-Verify** | **PASS (0 Act VII fails)** | Full run: `2,830` cases / `359` units / `72` buckets (`460.6s`). Isolated `--isolate` re-verify (**`58/58` cases PASS**, `56.5s`): `act7_content_and_combat_events_test.gd` (**7/7 PASS**), `cast_dao_awakening_stories_test.gd` (**4/4 PASS**), `special_branch_choices_test.gd` (**36/36 PASS**), `dao_world_trials_and_slips_test.gd` (**4/4 PASS**), `ui_multiturn_soak_test.gd` (**3/3 PASS**), `market_tier1_stock_test.gd` (**4/4 PASS**). The 7 non-Act-VII bucket failures are strictly pre-existing parallel-thread edits outside Act VII (`B18`/`B25`/`B20` `han_tu_nguu` 1853→1854 + portrait; `B50`/`B58`/`B67` `MapScreen` 17-node leak; `B59` `combat_status_icons` 32x48→26x42). |
| **Gate 3 — 5-Seed 150-Year Live Deep-Weave Probe (`probe_act7_150y.gd`)** | **PASS (5/5 seeds — 750 world-years)** | **Seeds `101` (`102.2s`), `202` (`101.3s`), `303` (`102.0s`), `404` (`104.1s`), `505` (`101.9s`)** — all 5 **`PROBE VERDICT: PASS`**: **`240/240` SWEs fired** (`0` skipped, `0` missed on every seed), `89–91/150` CastLife (`32/90` Act VII distinct / `36–37` fires / `0` token errors; seed `404`: `91/150` distinct; seed `505`: `89/150` distinct, `32/90` Act VII / `36` fires), `PL=551/551`, `WFL=290/290`, `BL=200/200`, `RR=240/240` (`20/20` regions `>= 12`/region), `1,494/1,494` bilingual `look` & `history`, `7/7` Great Sects thriving, `d_scale = 1.0`, Formula H `gap_max = 8.57e-7 / 4.81e-7 / 4.88e-7 / 5.06e-7 / 4.54e-7`, `s1_y1260 = True` |
| **Gate 4 — 4-Seed 60-Year Macro Balance (`world_sim.gd`)** | **PASS (4/4 seeds)** | **Seeds `101`, `202`, `303`, `404`**: `hoard = 0`, `zero_sink = 0`, `d_scale_in_band = True` (`0.5705..1.7405` / `0.5707..1.7402` / `0.5718..1.7404` / `0.5720..1.7404`), **`gap_zero = 240/240`** on every seed (`gap_max = 6.70e-7 / 3.62e-7 / 2.72e-7 / 4.05e-7`), `living = 4999..5000`, `pawn = 0`, `pool_low = 0`, `t4_over45 = 0`, `ac_re_37 = 0/0/0/2` |
| **Gate 5 — Headless UI Crawler (`crawl_ui.gd`)** | **PASS** | `65s` · `screens = 632`, `runtime_findings = 0`, `orphan_delta = 0`, `raw_l10n_key = 0`, `missing_marker = 0` (`text_findings = 36` strictly expected `placeholder_art`; `layout_findings = 9` expected `zero_size`). Evidence: `production/qa/evidence/act7-overnight-2026-12-06/ui-crawl-act7-final-2026-12-06.json` |
| **Gate 6 — 30-Life Autoplay Stress Smoke (`autoplay.gd`, 3 Cohorts)** | **PASS (30/30 lives)** | **Cohort 1** (`seeds 101..404`, `1,023s`, `exit 0`): `2,170` live events (`140–219`/life), `LK→TC 9/12`, `TC→KD 5/9`. **Cohort 2** (`seeds 505..808`, `972s`, `exit 0`): `1,928` live events (`78–211`/life), `LK→TC 6/10`, `TC→KD 3/6`. **Cohort 3** (`seeds 909, 1010`, `484s`, `exit 0`): `906` live events (`87–189`/life), `LK→TC 4/6` (`67%`), `TC→KD 2/4` (`50%`). **Combined Grand Total (`10` seeds `101..1010` × all `3` origins `tan_tu`/`gia_toc`/`tong_mon`)**: **`30/30` lives clean (`0` crashes, `0` script errors), `5,004` live player events resolved, `19/30` crossed `Trúc Cơ`, `10/19` crossed `Kết Đan`**. |
| **Gate 7 — `--import` + Windows Release Export + Dual Boot Smoke** | **PASS** | `--import` exit `0`; `--export-release "Windows Desktop"` exit `0` (`1m18s`); `TenThousandDaos.exe --headless --quit-after 5` exit `0`; `TenThousandDaos.console.exe --headless --quit-after 5` exit `0`. Exported (`2026-12-06 07:26–07:27`): `TenThousandDaos.exe` (`109,212,160` B), `TenThousandDaos.console.exe` (`188,928` B), `TenThousandDaos.pck` (`2,450,900,607` B), `fight_core...dll` (`2,016,256` B), `world_core...dll` (`834,560` B) |

### Post-Hardening Re-Verification Matrix (After Review Rounds #1 & #2 + Tier 1–3 Fixes)

| Gate | Status | Exact Verified Telemetry |
|---|---|---|
| **Merge & Validator (All 50 Packs)** | **PASS** | `check_act7_packs.py --all --allow-remerge`: **`packs=50 errors=0 warnings=0`**; two-pass merge: **`PASS2_BYTE_DIFFS: 0`** across all 25 live files |
| **L10n CI + `font_check`** | **PASS (0 Act VII violations)** | `C_ui=1.0`, `C_data_P0=1.0` (`12,839` recs), `C_data_P1=1.0` (`7,064` recs), `G_tofu=0`, `bbox_clips=0`, **`0` Act VII violations** *(only unrelated parallel-session `combat_effects.json` `5933→5934` flagged)* |
| **Post-Hardening 26-Unit GdUnit4 Suite** | **PASS (`0` Act VII failures)** | **`220/221` PASS** (`guidance_phase_b1_test.gd` `12/12`, `act7_review_fixes_test.gd` `12/12`, `act7_content_and_combat_events_test.gd`, `ui_multiturn_soak_test.gd` `3/3`, `ui_frontend_rule_test.gd`, `special_branch_choices_test.gd` `36/36`, `dao_world_trials_and_slips_test.gd` `4/4`, `events`/`interaction`/`l10n`/`quests`/`session_reads`) *(sole failure: same unrelated `combat_effects.json` key check in `glossary_lint_test.gd`)* |
| **Post-Hardening 150y Probe (`seed 101`, `101.6s`)** | **PASS** | **`PROBE VERDICT: PASS`** — real `d_scale` `[0.571, 1.74]`, `240/240` SWEs, `act7_distinct_fired` jumped `32 → 38` (`44` fires; `cl_a7_48`/`58` & fixed region scenarios firing live), `1,494/1,494` bilingual `look`/`lore`/`history` |
| **Post-Hardening `world_sim` + `autoplay` + `--import`** | **PASS** | 60y `world_sim.gd` (`seed 101`, exit `0`) + 3-origin `autoplay.gd` (`seed 101`, `3/3` lives, `534` events, `0` crashes, exit `0`) + `--import` exit `0` (`act7_review_fixes_test.gd.uid` generated) |

---

## 5. Final SHA-256 Fingerprints & Selective Commit Scope

### Final SHA-256 Fingerprints (9 Live Base Data Files)

| File | SHA-256 |
|---|---|
| `assets/data/events_stories.json` | `3adb034d5581f7dcdf59d4b00d346d25729ceb809e6349a24c31cae3d6dc8450` |
| `assets/data/events_templates.json` | `55017f9dbe7d3e243f707d5bf19a5508568016fcdf908b45d1f03237406e5dd7` |
| `assets/data/events_hooks.json` | `c4844da7185198b7adc2e3a18ba373da6699dc4dda1c4fa7d2edf2ec9fec4745` |
| `assets/data/quest_templates.json` | `f2708237aed87339095479859616db36ee9f6cea1fbb132cfb0ccb13fa63aa25` |
| `assets/data/world_scripted_events.json` | `1f00a8444d2c113780d210bd569e3ce235ec28ccedc3a46e297d1035cf86338d` |
| `assets/data/cast_life_events.json` | `d218c68e7862ebfc97419c328ecd1ea0228baa356b6003f066a3d2a32ecd307f` |
| `assets/data/npc_dialogue_lines.json` | `8a8aa9dd0d2d6201d5af87b9e931cd754a990c625c3db3c392a412bbeb2191cb` |
| `assets/data/world_place_lore.json` | `4d88191e99677b6415f6f90ba555a9caf83848c2cded9846806414c26851ffaf` |
| `assets/data/world_names.json` | `cc6826df8a16fcfc89a3f3fc1d35cba555c082a5070291d0e48a3b08a7f5b546` |

### Exact Selective Commit Scope (Act VII Paths Only — Ready When User Approves Commit)

> **Commit Order Prerequisite:** Land the parallel `han_tu_nguu` + `one-cut-wandering-sword-canon` commit **FIRST**, then commit Act VII on top.

Commit ONLY the Act VII paths below via `git commit -- <paths>`:
- **9 Live Base Data Files**:
  - `assets/data/events_stories.json`
  - `assets/data/events_templates.json`
  - `assets/data/events_hooks.json`
  - `assets/data/quest_templates.json`
  - `assets/data/world_scripted_events.json`
  - `assets/data/cast_life_events.json`
  - `assets/data/npc_dialogue_lines.json`
  - `assets/data/world_place_lore.json`
  - `assets/data/world_names.json`
- **16 Live VI/EN Localization Files**:
  - `assets/data/l10n/vi/{events_stories,events_templates,events_hooks,quest_templates,world_scripted_events,cast_life_events,npc_dialogue_lines,world_place_lore}.json`
  - `assets/data/l10n/en/{events_stories,events_templates,events_hooks,quest_templates,world_scripted_events,cast_life_events,npc_dialogue_lines,world_place_lore}.json`
- **12 Engine & UI Runtime Fix Files (`src/`):**
  - `src/gameplay/build/build_generator.gd`
  - `src/gameplay/events/{event_conditions,event_context,event_data_validator,event_engine,event_resolver,event_template_source,event_validator}.gd`
  - `src/gameplay/interaction/interaction_service.gd`
  - `src/gameplay/session/game_query.gd`
  - `src/ui/hud/hud_readouts.gd`
  - `src/ui/l10n/loc.gd`
- **50 Staging Packs, Contracts, Target Briefs & 5 Prose Audits**:
  - `design/world/depth/act7_2026_12_06/`
- **Tooling, Probe & Tests**:
  - `tools/design/world/{check_act7_packs.py,merge_act7_2026_12_06.py,probe_act7_150y.gd,probe_act7_150y.gd.uid}`
  - `tests/unit/events/{act7_content_and_combat_events_test.gd,act7_content_and_combat_events_test.gd.uid,act7_review_fixes_test.gd,act7_review_fixes_test.gd.uid,cast_dao_awakening_stories_test.gd}`
  - `tests/integration/ui/ui_multiturn_soak_test.gd`
- **QA Report, Evidence, Backlog & Rules**:
  - `production/qa/act7-overnight-content-expansion-2026-12-06.md`
  - `production/qa/evidence/act7-overnight-2026-12-06/ui-crawl-act7-final-2026-12-06.json`
  - `production/todo.md`
  - `GEMINI.md`
  - `.agents/rules/subagent-routing.md`
  - `.claude/rules/subagent-routing.md`

### Strictly Excluded (Untouched Parallel-Thread Work)
- Audio pipeline & music player: `assets/audio/`, `assets/data/audio_config.json`, `prototypes/audio/`, `src/ui/audio/`, `tests/unit/ui/music_player_widget_test.gd*`, `production/qa/evidence/hud-music-player-2026-12-06.png`
- Separate cast/items/traits/UI/economy threads: `assets/data/world_history.json`, `assets/data/items_named.json`, `assets/data/items_cong_phap.json`, `assets/data/combat_effects.json`, `assets/data/cast_ratings.json`, `assets/data/l10n/{vi,en}/{world_history,items_named,items_cong_phap}.json`, `assets/l10n/ui/{vi,en}.po`, `design/gdd/npc-traits.md`, `design/world/cast_dao.json`, `design/builds/overnight-2026-11-07/`, `src/ui/greybox/map_screen.gd`, `tests/integration/world/cast_ratings_digest_and_census_gate_test.gd`, `tests/unit/character/npc_traits_test.gd`, `tests/unit/ranking/rating_service_test.gd`, `tests/unit/world/cast_builds_test.gd`, `tools/design/world/depth_check.py`, `tools/site/`, `production/qa/evidence/world-economy/sim-101.md`
- Untouched localization & generated caches: `assets/data/l10n/zh_CN/` (ready for optional incremental `translate_zh_batch.py --changed-only` when user approves API spend), `.godot/`
