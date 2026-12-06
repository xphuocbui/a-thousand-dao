# Act VII Wave 3 & Wave 4 Independent Prose & Coverage Audit

- **Auditor**: `@endgame` (Wave 5 deliverable)
- **Scope**: All Wave 3 & Wave 4 packs — `pack_act7_w3_way_trials_b2.json` (12 Batch-2 Dao Way trials, 48 events), `pack_act7_w4_w3_voices.json` (`+12` WFL, `+12` BL), `pack_act7_w4_w3_castlife_quests.json` (`+6` CastLife, `+6` major quests), and all **800** Wave 3 + Wave 4 bilingual places (`pack_act7_w3_places_r01_05..r16_20.json` + `pack_act7_w4_places_r01_05..r16_20.json`), cross-checked against live `assets/data/`.
- **Overall Verdict**: **HIGH QUALITY — ZERO BLOCKERS.** Wave 4 hardening cleanly eliminated all Wave 1–2 structural issues (`0` repeatable Act VII `tree_point` grants, `0` `({*_realm})` parentheticals, `0` mixed EN sect romanization across W1–W4, `24` `var_cmp` Contract #4 VWL capstones, `61` W2/W3 motif rewrites). Across all 800 W3+W4 places, `0` fields fall below 70 chars, `0` EN parentheticals remain, `0` translated-sect romanizations occur, and EN opener diversity is nearly 100% unique (max `3` repeats across 800 `look_en` and `history_en` fields).

---

## Summary Scorecard

| Area Audited | Volume | Hard Errors | Key Strengths | Concrete Polish Opportunities (Wave 6) |
|---|---|---|---|---|
| **W3 Batch-2 Way Trials** (`pack_act7_w3_way_trials_b2.json`) | 12 stories, 48 events | 0 | Crisp sensory trials (`loi`, `phong`, `am`, `doc`, `cam`, `mong`, `tran_array`, `the`, `thu`, `hiep`, `thoi`, `nhan_qua`); 24 combat events; 0 repetitive jade-slip/warm-nod motifs after W4 rewrite | 10/12 stories (`story_a7w_18..27`) still track story variables without a `var_cmp` final-stage capstone |
| **W4 Voices** (`pack_act7_w4_w3_voices.json`) | 12 WFL, 12 BL | 0 | 6/6 Wave 3 flags covered with dual orthodox/unorthodox angles; unified Hán-Việt EN sect names; clean `exclude_cast_keys` & standard `Ties` kinds | None — cleanest pack in the campaign |
| **W4 CastLife & Quests** (`pack_act7_w4_w3_castlife_quests.json`) | 6 CastLife, 6 Quests | 0 | Tactile *Phàm Nhân Tu Tiên* quest hooks (copper rod, twin-leaf tester, snapped silk string, granite array token, half-tally, karma ledger); 2 organically probe-fireable CastLife scenarios; zero money minting | 2 of 6 W3 flags lack CastLife reactions (`array_and_body`, `beast_and_chivalry`); `qt_a7_43..48` each carry only 1 `offer_text` variant |
| **W3 + W4 Bilingual Places** (8 packs) | 800 places (4,800 fields) | 0 | `0` short fields (`<70`c), `0` EN parentheticals, `0` mixed sect romanization, rich historical dates & founders preserved across all 20 regions | Minor VI opener clustering (`"Thị trấn tường đá"` × 12 across W3 towns); 62 pre-Act-VII landmark places still lack `history` |

---

## Prioritized Wave 6 Polish Items

### 1. [HIGH IMPACT] Backfill Bilingual `history` on the 62 Pre-Act-VII Showcase Landmarks
- **Observation**: Once Wave 5 merges, **`1,494 / 1,494` (`100.0%`)** of continent places have distinct bilingual VI/EN `look` and `lore`, and `1,432 / 1,494` (`95.9%`) have bilingual `history`. The remaining **62 places without `history`** are pre-Act-VII showcase landmarks that already had deep `look`/`lore` (240–610 chars) before Act VII — including major markets (`Tương Phùng Thị`, `Hạc Đinh Thị`, `Thiên Quyền Thị`, `Thiều Âm Thị`, `Hạnh Hoa Thị`), hub towns (`Quy Điểu Trấn`, `Cựu Châu Trấn`, `Triều Một Trấn`), and sect HQs (`Hàm Nguyệt Trang`, `Hồng Đậu Trang`, `Bình Thủy Môn`, `Hoa Ổ Viện`, `Bách Vũ Các`).
- **Why it matters**: Players opening a major market or sect HQ currently see no `history` block, whereas adjacent minor villages deepened in Act VII Waves 1–5 display rich multi-century chronicles.
- **Wave 6 Action**: Author concise `history_vi` / `history_en` (130–220 chars, anchored in `world_history.json` dates & founders) for all 62 places so the entire continent reaches `1,494 / 1,494` across all three lore fields (`look`, `lore`, `history`).

### 2. [MEDIUM IMPACT] Wire `var_cmp` Contract #4 Capstones on the Remaining 10 Wave 3 Way Trials (`story_a7w_18..27`)
- **Observation**: Wave 4 wired `24` `var_cmp` `visible_when_locked: true` capstones (`14` `@endgame` + `10` `@origins-sects`). Across all 58 Act VII stories, **34 stories** still increment story-scoped variables across early stages without checking them via `var_cmp` at the climax — notably **10 of the 12 Wave 3 Batch-2 Dao Way trials** (`story_a7w_18` `breeze`, `19` `shade`, `20` `venom`, `21` `chord`, `22` `lucid`, `23` `node`, `24` `sinew`, `25` `bond`, `26` `valor`, `27` `tempo`; only `17` `volt` and `28` `karma` received capstones in Wave 4).
- **Wave 6 Action**: Add `var_cmp >= 3` Contract #4 VWL climax choices (paired `lock_hint_vi`/`lock_hint_en`, `<= 4` choices) to `story_a7w_18..27` so every Batch-2 Dao Way trial tangibly rewards players who consistently embodied that Way across stages 1–3.

### 3. [MEDIUM IMPACT] Close the 2-Flag CastLife Gap for Wave 3 Dao Way Flags
- **Observation**: `pack_act7_w4_w3_voices.json` reacts to all `6/6` Wave 3 `ov_act7_w3_way_*` flags (`wfl_187..198`), while `pack_act7_w4_w3_castlife_quests.json` (`cl_a7_21..26`) reacts to `4/6` (`storm_and_gale`, `shadow_and_venom`, `zither_and_dream`, `time_and_karma`) plus 2 world-state scenarios (`cl_a7_24` sect war, `cl_a7_25` 1327 boundary stele). Two Wave 3 world flags — `ov_act7_w3_way_array_and_body` and `ov_act7_w3_way_beast_and_chivalry` — currently produce NPC dialogue rumours but no CastLife off-screen ripple scenario.
- **Wave 6 Action**: Add `+2` CastLife scenarios (`cl_a7_27`, `cl_a7_28`) reacting to `ov_act7_w3_way_array_and_body` and `ov_act7_w3_way_beast_and_chivalry` (zero money minting) for `6/6` CastLife parity.

### 4. [LOW-MEDIUM IMPACT] Add a 2nd `offer_text` Variant to Wave 4 Quests (`qt_a7_43..48`)
- **Observation**: All 6 Wave 4 Dao Way-Trial quests (`qt_a7_43..48`) have sharp sensory offers and varied stage loops (`defeat` + `craft`/`mission`/`visit`/`event`), but each supplies only **1** `offer_text` string in VI and EN. Repeat spawns on the quest board will display identical opening text.
- **Wave 6 Action**: Add a second distinct `offer_text` variant (VI + EN, exact token parity) to each of `qt_a7_43..48`.

### 5. [LOW IMPACT — STYLISTIC] De-Cluster `"Thị trấn tường đá..."` VI Town Openers in Wave 3 Places
- **Observation**: Across all 800 W3+W4 places, EN prose variety is exceptional (`max 3` per 4-word opener in `look_en` and `history_en`; `0` EN parentheticals). In Vietnamese `look_vi`, however, `"Thị trấn tường đá..."` opens **12** Wave 3 towns (`w3_places_r06_10`: 3, `r11_15`: 4, `r16_20`: 5), and `"Tòa pháo đài đá..."` opens **5** forts. In EN, `"crimson"` appears in `50/800` places (`6.25%` — natural for southern cinnabar/volcanic regions, slightly frequent elsewhere).
- **Wave 6 Action**: Re-open 8–10 of those `"Thị trấn tường đá..."` VI leads with specific architectural/geographic anchors (canal sluices, watchtower bells, timber wharves, tiled market lanes) so town-hopping feels just as varied in VI as in EN.

### 6. [LOW IMPACT — LEGACY CLEANUP] Evaluate Two Pre-Act-VII Repeatable `tree_point` Pulses
- **Observation**: All Act VII pulses (`ev_a7p_*`) and **100%** of `events_hooks.json` templates now have `0` repeatable `tree_point` grants. Only two legacy pre-Act-VII pulses in `assets/data/events_templates.json` — `don_ngo` (*"Đốn ngộ"*) and `dao_an_co_vat` (*"Cổ ngọc Đạo Đồ"*) — remain unmarked (`once_per_life: null`).
- **Wave 6 Action**: If design wants zero repeatable `tree_point` faucets globally (not just Act VII), add `once_per_life: true` to `don_ngo` and `dao_an_co_vat` in a dedicated non-Act-VII balance commit and tighten `act7_content_and_combat_events_test.gd` from `ev_a7*` to all pulses.

### 7. [LOW IMPACT — COVERAGE] Minor-Sect Multi-Stage Story Cameo (`suong_tung`, `bach_vu`, `hoa_tinh`, `hong_lo`)
- **Observation**: All `50/50` active sects appear in live event data (`events_stories` + `events_hooks` + `events_templates` + `world_scripted_events`), and `46/50` have explicit story-level references in `events_stories.json`. Four small sects (`suong_tung`, `bach_vu`, `hoa_tinh`, `hong_lo`) appear via hooks/SWEs/text rather than dedicated story scopes (`suong_tung` appears in hooks & SWEs only).
- **Wave 6 Action**: Optional 1–2 short minor-sect vignette stories featuring `suong_tung` + the remaining minor sects if Wave 6 adds narrative breadth.
