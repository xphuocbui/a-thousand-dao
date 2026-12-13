# Phase D (Final Polish Wave) — Independent Review (Opus)

- **Reviewer:** Claude Opus 5.5 (independent review sub-agent, read-only)
- **Date:** 2026-12-13
- **Scope:**
  - **D1:** heroine romance lines and spouse-aware greetings.
  - **D2:** `court_03` phá giới / xuất am framing and the 12-arc audit.
  - **D3:** 28 named routes and their UI.
  - **D4:** diagram origin stamps and `items_named` provenances.
  - **D5:** 60 upgraded third choices, the `hoa_than` → `4` change, and the quest_templates `_doc`.
- **Method:** file reads, `git diff` and read-only `python -I` scans of the working tree (uncommitted Phase D changes on `main` @ `c9ffe10bf`).
  - No Godot or GdUnit4 runs.
  - No writes outside this file.
  - `zh_CN` was excluded by project rule.

## Verdict: **PASS WITH FIXES**

| Tier | Count |
|---|---|
| P0 | 0 |
| P1 | 2 |
| P2 | 4 |
| P3 | 19 |

Most of the Phase D content is clean. The heroine lines are complete and in canon, the routes match the geography, all 754 provenances are bilingual and the D5 data validates. Two things block closing the phase:

1. **`court_03`:** the arc tells the player that Văn Thanh Lê leaves her sect, but no system makes that true. Year 1345 then promotes her to elder of the same sect.
2. **No UI screenshots:** Phase D changed the Places panel and the character window, but there are no retained screenshots for either. The project standard makes UI evidence a blocking gate.

---

## P1 — must fix before Phase D closes

### P1-1 · `court_03` claims Văn Thanh Lê leaves Lê Hoa Am; the world never changes it, and 1345 promotes her to elder of the same sect
**Files and IDs:**
- `assets/data/cast_life_events.json:1611` `court_03_glacier_cairn`: stage-2/3 text and the D2 phá giới / xuất am hoàn tục framing, plus flags `cl_court_03_trial` and `cl_court_03_vow`.
- `src/gameplay/world/cast_life_engine.gd:~893`: the Phase D `marital_status = "married"` write.
- `assets/data/world_scripted_events.json:19634` `swe_cr_1345_continental_golden_tide`, branch `harmonized_tide` at line 19647.

**Root cause:**
- `CastLifeEngine` branch mutations only cover these: `tie_delta`, `set_world_flags`, `sect_relations_delta` and `grant_dao_lu`.
  - None of them change `sect_id`, `sect_rank` or the celibacy vow.
  - After the arc, `van_thanh_le` is still `sect_id = le_hoa` and `chan_truyen` in a `celibate_strict` sect. Phase D now also sets her `marital_status = "married"`.
- Later, the canon 1345 event branch `harmonized_tide` applies `rank: "truong_lao"` in `le_hoa` (the sealed-cold-sutra elder). Its `forbidden_flags` do not include `cl_court_03_trial` or `cl_court_03_vow`.
- Net effect: a married Lê Hoa Am elder, and lore that contradicts the courtship the player just watched.

**Branch detail:** stage 2 sets `cl_court_03_trial` on all three branches (`war_crossed`, `player_blessed` and `peaceful_trial`). Stage 3 `blessed_vow` and `quiet_vow` set `cl_court_03_vow` and `grant_dao_lu`, which is where Phase D writes `married`. `war_parting` sets `cl_court_03_parted`.

**Minimal fix (either option):**
- **(a) Make the leaving real.**
  - Add a branch mutation (for example `leave_sect: true`, which sets `sect_id = ""` and `sect_rank = ""`, then calls `mark_hook_dirty`) to stage 3 `blessed_vow` and `quiet_vow`. A small `CastLifeEngine` handler is needed beside `grant_dao_lu`.
  - Add `cl_court_03_vow` to the `forbidden_flags` of the `swe_cr_1345` `harmonized_tide` and default branches, or give those branches a non-`van_thanh_le` actor fallback. A parted Văn Thanh Lê can plausibly stay and rise.
  - If the stage-2 trial text already has her leaving, move that wording to stage 3.
- **(b) Reframe the text.** Rewrite D2's xuất am / hoàn tục lines (base, en and vi `courtship.court_03_glacier_cairn.*`) to a sanctioned exception she makes while staying in the sect, and do not set `married` for this arc.
- **Recommended:** (a). It is the only option that keeps the Phase D framing.

### P1-2 · No retained Phase D UI screenshot evidence
**Files:** `production/qa/evidence/`. It has `phase-a*`, `phase-b*` and `phase-c*` folders. The `phase-d-*` files there are from the unrelated 2026-12-03 art phase.

**Root cause:** Phase D changed screens the player sees, but nothing was captured:
- **Places panel:** the row route summary (`places_panel.gd:1304` `_route_summary_text`), the tooltip's "Major Routes:" block (`:1430` `_row_tooltip`, `:1488`), and route search.
- **Character window:** the new `FormationOrigin` label (`character_window.gd:4035`).

`.claude/docs/coding-standards.md` makes UI and Visual evidence **BLOCKING**: "A parse check is not a run."

**Minimal fix:** capture and keep, in `production/qa/evidence/phase-d-final-polish/`:
1. A Places panel row with a named route ("Route: … via …").
2. The row tooltip with two named routes, in EN and VI, to check length and clipping. See P3-9.
3. The character-window Formations card with an origin line.
4. A spouse greeting in the interaction window, married and widowed.

---

## P2 — should fix

### P2-1 · Spouse greetings permanently replace an NPC's own greeting, and they ignore the attitude band
**File:** `src/gameplay/interaction/dialogue_voice.gd:363–460`. `allow_spouse_greet` is at `:385`; the spouse pools are inserted at `:390` and `:453`.

**Root cause:**
- **Named NPCs:** for 14 NPCs (6 married, 8 widowed), person `accept_married` / `accept_widowed` lines replace the NPC's own `greet.accept` person lines outright. Their hand-written signature greetings are never heard again.
- **Generic lines:** generic married and widowed pools come before every `tone:band` candidate for about 346 NPCs. There is no interleave like the 50% `react_slot` used for reactive lines.
- **Band:** the spouse pool skips only the `hostile` band. A `cold`-band NPC therefore says warm lines ("nothing outshines meeting a kind soul…").

**Minimal fix:**
- Gate spouse lines behind a roll, for example a ~35% `spouse_slot` derived from the same seed as `react_slot`.
- Restrict them to `band in ["warm","friendly","neutral"]`.
- Merge the person spouse lines with the person `greet.accept` lines instead of replacing them.

### P2-2 · Six courtship arcs still put vow headlines on their `war_parting` (parted) outcomes
**Files:** `assets/data/cast_life_events.json` (courtship arcs), plus `assets/data/l10n/{en,vi}/cast_life_events.json` keys `courtship.<id>.s3.war_parting`.

| Arc | Headline on the parted branch |
|---|---|
| `court_01` | "Vow at the Sunset Shoal" |
| `court_02` | "Thaw Upon the Granite Bench" |
| `court_05` | "Sunlight Without Seclusion" |
| `court_06` | "Two Red Seals on One Sheet" |
| `court_08` | "Golden Harvest on Emerald Terraces" |
| `court_09` | "Vow Amid the Deep Pine Sea" / "Lời Hẹn Giữa Biển Tùng Xanh" |

**Root cause:** the D2 "12-arc audit" fixed only `court_10–12`. On these six arcs the parted outcome, where the couple is separated by war, still shows a happy-ending headline.

**Minimal fix:** retitle each `s3.war_parting` headline as a parting, for example "Parted at the Sunset Shoal". Update base, en and vi together.

### P2-3 · The continent exporter would erase all 28 route names
**Files:**
- `tools/design/map/export_continent.py:82–230` emits route records as `{a, b, kind, tiles, km, cost}`, with no `id`, `name`, `name_han` or `lore`.
- `assets/data/world_continent.json` `_doc`: "do not edit by hand … re-export".

**Root cause:** the 28 Phase D route names (for example `rt_hoang_van_bien_lo` at `:65043`) and Phase A's hand-added routes exist only in the generated file. The next re-export silently removes them. `GameQuery._named_routes_index` (`game_query.gd:1227`) then finds nothing, and the UI falls back without any error.

**Minimal fix:**
- Move the names into a design-side overlay (for example `design/world/route_names.json`, keyed by `(a,b)` pair), and have `export_continent.py` merge it into the route records.
- Alternatively, have the exporter carry forward `id`, `name`, `name_han` and `lore` from the existing output by pair key.
- Add a check that fails the export if a previously named pair loses its name.

### P2-4 · Two diagram origins credit sects whose craft contradicts the diagram
**File:** `assets/data/crafting_diagrams.json`, `origin` field (mirrored in `l10n/{en,vi}`).

| Diagram | Problem |
|---|---|
| `tho_bich` (`:2556`) | The idea says "earth and body sects", but the origin credits **Vạn Hác Viện**, the zither / sound sect. Meanwhile `cam_am` (music) does not mention Vạn Hác. |
| `kim_cuong` (`:5135`) | The idea says "Buddhist great sects", but the origin credits **Mục Vân Trang** (horse manor, `beast_taming`, minor) and **Tuần Tùng Đường** (road wardens, minor). |

**Root cause:** the origins were written without checking `taught_by` or the sects' craft and archetype in `sects_teaching.json`.

**Minimal fix:**
- `tho_bich`: retarget to an earth or body sect.
- `cam_am`: add Vạn Hác.
- `kim_cuong`: retarget to a Buddhist great sect.
- Update all three locale files.

> **Ratings digest note:** `RatingService.cast_asset_digest` hashes the whole of `crafting_diagrams.json`, so editing it again means re-baking `cast_ratings.json`.

---

## P3 — polish / low risk

### D1 — dialogue

**P3-1 · The pre-bond senior softening never runs in live play.**
- **Location:** `dialogue_voice.gd:363`, condition `verb_id == "dao_lu" and result == "accept" and row == "senior"`.
- **Root cause:** in live play `_exec_bond` (`interaction_service.gd:~1640–1720`) pins the `dao_lu` tie *before* `pick_line` (`:~576`). By then the address row is already `dao_lu`, never `senior`.
- **What is left:** only the unit test reaches this branch. The **refuse** path is never softened, so a senior heroine still answers with "bản tọa" / "lão thân" + "tiểu hữu".
- **Fix:** compute the pre-bond row before `_exec_bond` mutates the ties (pass it in `forms`), or apply the softening for `refuse` as well.

**P3-2 · Generic widowed lines imply old age.**
- **Lines:** "an old soul's nostalgia" / "tuổi già hay hoài niệm", "lifts an old heart", "long ago".
- **Conflict:** 13 `widowed_open` widows are visual band `prime`.
- **Fix:** neutral wording, or gate these lines on the `elder` age band.

**P3-3 · Hard-coded self-address in a VI line.**
- **Location:** `l10n/vi/npc_dialogue_lines.json`, `tu_nhat_minh`, widowed line 1.
- **Problem:** it hard-codes "Lão phu" instead of `{self}`.
- **Fix:** use `{self}`.

**P3-4 · `_wh_name_by_key` is a static data cache that is never cleared.**
- **Location:** `dialogue_voice.gd:105` and `:789–797`.
- **Root cause:** it is never invalidated when the GameData changes (new game, or tests with a different db). This also goes against ADR-0006's "zero static var state".
- **Fix:** key the cache by the `GameData` instance id, or keep it in `s._read_cache`.

**P3-5 · The D1 test never covers the live `dao_lu` tie.**
- **Location:** `tests/unit/interaction/phase_d_dialogue_voice_test.gd`.
- **Problem:** it calls `pick_line` directly without the tie, so it never covers the live address-row path (see P3-1).
- **Fix:** add a case that calls `Ties.add_pinned(..., "dao_lu", ...)` before `pick_line`.

### D3 — routes

**P3-6 · `rt_hoang_van_bien_lo` lore gives the wrong direction.**
- **Location:** `world_continent.json:65043`.
- **Problem:** the lore says Year-649 relief trains "marched north". Canon C134 says the Hoàng Vân granaries "feed the south", and the route runs east (dx +20, dy −2).
- **Fix:** "marched east toward …".

**P3-7 · "Public steelyards" is cloned.** The phrase appears in both the Vật Hoa Thị and Thiên Quyền Thị route lore. Vary one of them.

**P3-8 · VI glosses only reverse the name.**
- **Problem:** many VI glosses just put the name back to front, for example "Thúy Vi Cổ Đạo (Cổ Đạo Thúy Vi)", so the tooltip says nothing new.
- **Also mismatched:** Nam Bắc → "Đại Đạo Nam Bắc"; Ngọc Hồ → "Hải Đạo Băng Ngọc Hồ".
- **Fix:** VI gloss = a short meaning, or omit the parenthesis when `gloss == name`.

**P3-9 · The tooltip can get very long.**
- **Location:** `places_panel.gd:1430–1500`.
- **Problem:** up to 2 routes, each with about 40–60 words of full lore, are stacked on top of the feature and black-market lore.
- **Fix:** show name (gloss) plus the first sentence, and put the full lore in a wiki or the Places detail view.

**P3-10 · One place shows only 2 of its 3 named routes.**
- **Problem:** Lam Yên Thị touches 3 named routes, but the UI limit is 2, so one never shows.
- **Fix:** acceptable as is; document it, or raise the limit for ports.

**P3-11 · The "via" label may name the wrong route.**
- **Location:** `places_panel.gd:1312–1317` and `:1446–1449` (`ui.places.route_via`).
- **Problem:** the label pairs the `TravelGrid.trip(...,"ground")` optimum duration (`game_query.gd:294`) with the adjacency `direct_route` name. The fastest trip may not use the named route.
- **Fix:** label it "Route: X · nearby road: Y", or compute the duration over that route.

**P3-12 · A sea lane with no port at either end.** `rt_ngoc_ho_bang_hang` (`:69059`) is a `lane` between two non-port endpoints. The kind predates Phase D; worth a design glance.

**P3-13 · The route test mutates a shared session.**
- **Location:** `tests/unit/world/phase_d_named_routes_test.gd`.
- **Problem:** it mutates the shared `TestFixtures.cached_session` and restores it only at the end. A failure mid-test leaves the session polluted for later suites.
- **Fix:** deep-copy, or restore in `after_test`.

### D4 — origins and provenance

**P3-14 · More origin/sect fits (lore, minor).**

| Diagram | Credited to | Better fit |
|---|---|---|
| `huyet_hai` (`:4651`, blood path) | Hồng Đậu Trang (poison / charms) | Dạ Quang Môn, the "blood sabres" sect |
| `phong_loi` | Lạc Hà / Vân Khởi | Thính Vũ, the lightning sect |
| `van_thu` (beast-taming) | Phượng Minh | Mục Vân / Vụ Ẩn, the beast_taming archetypes |
| `ba_hoa` ("Daoist") | mercantile Lạc Hà | — |
| `quy_giap` ("righteous") | neutral Mục Vân | — |
| `nhat_nguyet` ("great sects") | partly minor Hàm Nguyệt | — |
| `kim_chung` | Minh Loan (bell casting) | plausible, but check |
| `pha_quan` | Chân Kim (assaying) | plausible, but check |

**P3-15 · One provenance names a holder who does not hold the item.**
- **Location:** `items_named.json:5713` `earth-stone-debt-necklace`.
- **Problem:** it says "Issued to Chu Tinh Khu (Thiên Xu Tông)", but Chu Tinh Khu is neither its base holder nor a gear holder in `cast_builds`. It is the 1 of 116 holder claims that is not backed.
- **Fix:** name the real holder, or make it "issued by Thiên Xu Tông".

### D5 — third choices

**P3-16 · The 60 new third choices all play alike.**
- **Problem:** all 60 use `check: none` with no failure branch, and they fall into a few effect shapes:

  | Effect shape | Templates |
  |---|---|
  | `tu_vi` + `khi_huyet` loss | 11 |
  | `tam_ma` + `tu_vi` | 10 |
  | `khi_huyet` + `tam_ma` | 9 |

- **Also lost:** 54 of the replaced old choices had small `tam_ma` or relationship effects, and those are gone.
- **Fix:** give 10–15 of them a `check` with a failure branch on the next content pass.

**P3-17 · 15 changed templates no longer have any `cautious`-tagged choice.**
- **Affects:** trait-aligned choice weighting and NPC auto-choice.
- **Fix:** tag one choice `cautious` where the fiction allows. The 15 templates are `lao_gia_ban_thao`, `ev_a7p_08`, `ev_a7p_23`, `ev_a7p_25`, `ev_a7p_37`, `ev_a7p_39`, `ev_a7p_45`, `ev_a7p_129`, `ev_a7p_138`, `ev_p3_high_realm_01`, `ev_p3_high_realm_02`, `ev_p3_high_realm_10`, `ev_p3_high_realm_13`, `ev_p3_high_realm_17` and `ev_p3_high_realm_21`.

**P3-18 · A `{npc}` token in EN only.** `ev_a7p_49` (`events_templates.json:8857`; VI at `l10n/vi/events_templates.json:1734`): the EN text uses `{npc}` and the VI does not. Harmless; align when next touched.

**P3-19 · Some labels are long.** The longest new choice labels are about 78–80 characters. Check them for wrapping in the event window (part of the P1-2 screenshots).

---

## Verified clean

### D1
- **Coverage:**
  - 16/16 heroines have `dao_lu` and `propose_dual_cultivation` accept and refuse lines: 312 lines in EN and VI.
  - 0 duplicates, token parity between EN and VI, and base equals VI.
  - No English in VI (rescanned with diacritic-safe lookarounds: 0 hits).
- **Canon:** the lines are faithful to each heroine's wants and secrets. Spot-checked `do_thanh_tieu`, `ninh_da_dang`, `vuong_kim_tri`, `tham_tich_vu`, `tieu_lac_anh`, `hua_thanh_dao`, `ve_tinh_han`, `to_cam_loan` and `trieu_xich_ha`.
- **Live path:** `_exec_bond` and `_exec_trait_verb` reach `pick_line` with verb `dao_lu` / `propose_dual_cultivation`.
  - `refuse` is reachable: `_exec_trait_verb` gates `propose_dual_cultivation` on `_accept_score(...).accept` (`interaction_service.gd:1968–1981`), and `_exec_bond` refuses before tying.
  - The 4 timed-arrival heroines (`to_ngan_tuyet`, `chu_hoa_linh`, `diep_hoang_ha`, `nguyet_thanh_tra`) carry `cast_key` on spawn (`cast_life_engine.gd:~709`), so their `person_lines` resolve.
- **Marital data:** 210 married, 122 vowed_widow, 14 widowed_open, 34 vowed, 114 solitary.
  - Every married NPC has a living `dao_lu` tie.
  - Every widow has `late_spouse` or `late_dao_lu`, all `late_dao_lu` keys resolve, and the names match.
- **Spouse greetings:**
  - The 14 person spouse greetings match the data.
  - `{spouse}` and `{late_spouse}` appear only in spouse pools.
  - Excluded as intended: the player's own spouse, the hostile band, and unresolvable late labels. `on_thuc_ha` and `sam_van_nuong` resolve to "", so they get no widow line.
- **Spouse tokens:**
  - EN mode gives "my Dao Companion" and "my late companion".
  - `_clean_late_spouse_label` strips the "late wife/husband" prefix and the parenthetical.
  - Capitalisation after an empty vocative is handled (`_capitalize_start` / `_capitalize_sentence_boundaries`, `:324–325`).

### D2
- **Text-only edits:** `court_09–12` and the `ta_tuyet_ngan` edits are text only ("linh chi", "Ngân Hà", "cổ cầm", "Thúy Vi Tông", stage names). The `ta_tuyet_ngan` bio is mirrored in `l10n/{en,vi}` `arrival.ta_tuyet_ngan`.
- **Locale parity:** all courtship l10n EN/VI records match the base, with 0 mismatches and 0 missing.
- **Protection:** `mac_tam_phong` and `van_thanh_le` are protected from random pairing.
- **Ties:** `Ties.add_pinned(..., authored=true)` succeeds for vowed actors.
- **Hook guards:** the `cl_court_03_*` hook guards are present (`events_hooks.json:88267–88290`).

### D3
- **Inventory:** 28 named routes (14 trunk, 8 road, 6 lane). All are pre-existing route edges; only the names were added.
- **Locale:** EN and VI l10n cover all 28, with no English in VI.
- **Lore against geography:**
  - Elevations: Vũ Lâu 2.19 → 0.07, matching "two thousand metres"; Thính Vũ Lâu 2.8 km.
  - North/south directions, region names and holders.
  - Years 205 (A049) and 1001 (N-thuy_vi-03).
  - The one exception is P3-6.
- **PO strings:** `ui.places.route_via` and `ui.places.named_routes_heading` exist in en/vi.po and match the existing `ui.places.route*` style.
- **Code:**
  - The `_named_routes_index` cache key includes locale, GameData instance and routes size.
  - `refresh_locale` re-resolves the names through `Loc.resolve_optional_data`.
  - Search matches route name and gloss.
  - Kind priority is trunk > lane > road (`game_query.gd:1213`).

### D4
- **Diagram origins:**
  - 50/50 have origins, keyed by bare id in `l10n/{en,vi}/crafting_diagrams.json` (the key `_resolve_diagram_origin` uses, `character_window.gd:5220`).
  - Base equals EN, and there is no English in VI.
  - Every named place exists (Tuyền Cơ Đài, Thạch Thượng Tuyền, Châu Liêm Đình, Hoành Thúy Đình, Văn Lôi Đài, Tố Tâm Động, Xu Trụ Phong, Bích Ngô Đình, Thiết Mã Cảnh, Đào Nguyên Cảnh, Cửu U, Dục Nhật Đảo, Vạn Cốt Trủng, Cố Lũy, Cô Phàm Các, Không Sơn Viện, Cửu Thiều Cung, Phá Quân Môn).
- **Provenances:**
  - All 754 `items_named` have bilingual provenance. All were reviewed, since HEAD had none to diff against.
  - 115 of 116 holder claims are backed by the base holder or `cast_builds` gear, and none names a dead holder.
  - Year claims match history: 480 (Phượng Minh founding), 508, 509, 590, 705, 781, 803, 874, 906, 910 (Họa Tinh founding), 1003 and 1158.
  - The only VI duplicates are shared set holders.
- **UI:** the `FormationOrigin` label is light-on-dark (#C9B896 on the dark card), next to FormationIdea (#D4C5A6). The tooltip gets `lore = origin`.
- **Ratings digest:** `cast_ratings.json` was rewritten (00:45) after the diagrams edit (00:39), so the digest was presumably refreshed. See Not verified.

### D5
- **Scope of change:** exactly 60 templates changed, each at choice index 2 only.
- **Validity:**
  - All tags, effect types and money sources (`commons` / `stash`) are valid.
  - No player-only effects on the 4 `npc_capable` templates.
  - Every choice carries a cost, so none is a free gain; negative "always" costs go to `commons`.
- **Locale:** EN/VI l10n is present, VI equals base, and there are no duplicate labels.
- **`hoa_than` → `4`:**
  - The 2 hooks (`events_hooks.json:~132637`, `~132789`) now use int `4`.
  - `event_conditions._realm_idx` already resolved the string, so behaviour is unchanged.
  - No string realm values remain.
- **quest_templates `_doc`:**
  - The counts are correct: 24/54/109/38, 225 in total.
  - `offer_kinds` covers sect 205, person 187 and board 54.
  - All 7 stage kinds are present, and the orphan / drop / skip paths exist.

### Out of scope, noticed
- `src/gameplay/events/event_resolver.gd:692–700` (`resolve_mercy`) now also calls `_db.mark_dead`, `_db.put` and `Families.apply_widow_transition`.
- Callees confirmed by grep:
  - `WorldDB.mark_dead(rid)` at `world_db.gd:1755`;
  - `Families.apply_widow_transition(gd, db, dead)` at `families.gd:211`;
  - the resolver members `_gd` and `_db` at `:9–10`.
- The arity matches. The change was not reviewed further.

## Not verified
- **No Godot or GdUnit4 runs**, by instruction: no test results, validator runs, rendering, clipping or font checks. The two Phase D test files were read, not run.
- **`cast_ratings.json` digest:** not checked against the new `crafting_diagrams.json` hash. Only the file times were compared.
- **Label contrast, colour-blind legibility and tooltip overflow:** need the P1-2 screenshots.
- **How often spouse greetings come up and how they feel in play:** inferred from code only.
- **How the NPC choice AI uses the tags** (D5 `cautious` coverage): not traced through `event_resolver` auto-choice.
- **Routes where the fastest trip avoids the named route** (P3-11): not enumerated.
- **D5 effect parameter shapes and insufficient-funds behaviour:** checked with a Python replica of the validator rules, not the engine `event_validator` or `event_resolver`.
- **D1 spot-check bias:** not every heroine's lines were checked against canon; 9 of 16 were spot-checked.
- **`zh_CN`** locale data was excluded by project rule.
- **The exact Phase D item subset:** HEAD has no l10n provenance to diff against, so all 754 items were reviewed instead.
