# Phase A + B Retroactive Review (Opus) — World Content Polish

**Date:** 2026-12-13 · **Reviewer:** Claude Opus 5.5 (independent, read-only) · **Baseline:** `git diff c9ffe10bf` + untracked files (142 files changed)
**Method:** source reading of every Phase A/B code diff, read-only `python -I` audits over `assets/data/*.json` and the `l10n/{en,vi}` overlays, viewing the 6 retained evidence PNGs. No Godot / GdUnit4 run. `zh_CN` excluded by standing rule. Items already covered in `REVIEW-PHASE-C-OPUS.md` / `REVIEW-PHASE-D-OPUS.md` are not repeated.

## Verdict

**PASS WITH FIXES**

| Tier | Count |
|---|---|
| P0 | 0 |
| P1 | 1 |
| P2 | 5 |
| P3 | 19 |

The structural work holds up: romance gates, the 18+ floor for courtship actors, the marriage graph, master ties, legendary-item resolution, origins, routes, Wonders, place lore and the glossary all audit clean. Every Phase A and Phase B council fix I could check landed (list under "Verified clean").

The single P1 is a set of age callbacks in the seed2 dao_lu sequel stories that the A2 "18+ floor" sweep missed. They still say the romance began when the heroine was 15–16.

**Revision note:** a first draft listed a raw-`{fallback_actor}` chronicle bug as P1. An id-join audit disproved it (see P3-19), so it is now a dead-data P3.

---

## P0

None.

## P1 — must fix before the campaign closes

### P1-1 · Sequel dao_lu stories still refer to heroines at 15–16, which breaks the A2 18+ floor
- **Where:** base `assets/data/events_stories.json`; overlays `assets/data/l10n/en/events_stories.json` and `.../vi/events_stories.json`.

  | Event | Base line | Overlay | Text |
  |---|---|---|---|
  | `st_s2_bnl_3a` (bach_ngung_lo) | 67076 | EN 7975-7977 | "…where a shy **sixteen-year-old** once pressed a fern…" |
  | `st_s2_smd_3` (sam_man_dang) | 70399 | EN 8633 ("her fifteen-year-old self"); VI 5728 | Base VI: "y như thuở mười lăm" |
  | `st_s2_dtt_1` choice 1 (do_thanh_tieu) | 68105 / 68192 | VI 5294 | "{other} mỉm cười tự tin hơn hẳn thuở **mười lăm**…" |
  | `st_s2_ndd_1` | 72382 | EN 9047; VI 6125 | EN "…laughs lightly just as she did **at sixteen**…"; VI "cô bé mồ côi" framing |

  "teenage" / "teen" also appears in `st_s2_bnl_3b`, `st_s2_dtt_1`, `st_s2_txh_3b`, `st_s2_smd_2` and `st_s2_ndd_2`. These are borderline now that the heroines are 18–19, but they read as a callback to an under-18 first meeting.
- **Rule anchor:** `COUNCIL-POLISH-REPORT.md:77, 158, 601` names do_thanh_tieu, bach_ngung_lo, tham_chieu_anh, ninh_da_dang, trieu_xich_ha and vuong_kim_tri as under-18 `story_dl_` heroines and requires them bumped to 18+ for the dao_lu / Song Tu gates.
- **Romance context (confirmed):** all 10 `story_seed2_*` stories contain dao_lu effects, so these are courtship sequels. The callbacks place the first romance stage at 15–16.
- **Root cause:**
  - Phase A2 moved the birth years: the four heroines above are now born 1182, so they are 18–19 at the story stages. Timed arrivals are 18–24.
  - The sequel prose was not swept. All four EN strings and the VI "thuở mười lăm" lines already exist unchanged at baseline `c9ffe10bf`.
  - The locales now disagree. For ninh_da_dang (`st_s2_dsn_1`, base 71811), VI already says "cô bé mồ côi **mười tám** tuổi", while the EN `st_s2_ndd_1` still says "at sixteen". The second VI hit, `st_s2_dsn_3` (base 72171, "từ cô bé mồ côi…"), is age-neutral and fine.
- **Minimal fix:** reword each callback in base, EN and VI to an age-neutral phrase ("when you first met", "the young woman at the lantern fair") or to an explicit 18+. Then re-run the A2 number scan over `events_stories`, `events_hooks`, `npc_dialogue_lines` and `cast_life_events` with the patterns `sixteen|fifteen|seventeen|teen|mười (lăm|sáu|bảy)|cô bé`.

## P2 — should fix

### P2-1 · Authored grudge `kind` (pact / counter_coalition / border_dispute) is ignored
- **Where:**
  - Data: `assets/data/world_history.json` grudges. There are 16 in total, 10 of them new in Phase B, typed by `kind`.
  - Code: `src/gameplay/sects/sect_politics.gd:379-400` (`setup`).
- **Root cause:**
  - `setup` loads only `grudge[b] = g.g` (lines 399-400) and never reads `kind`.
  - Starting `relation` is never set to `"pact"`.
  - `attitude_target` adds `p_k` only when `relation == "pact"` (line 668).
  - So the authored "pacts" and counter-coalitions are just grudge numbers, and the alliance flavour in Phase B lore is not reflected in diplomacy.
- **Minimal fix:** in `setup`, when `kind == "pact"`, call `_set_relation(a, b, "pact")` and skip the negative grudge. Map `counter_coalition` to a pact among its members. Alternatively, if this is intended, document in the world_history `_doc` that `kind` is flavour only.

### P2-2 · 12 sects' runtime archetype disagrees with their authored archetype
- **Where:**
  - `src/gameplay/sects/sect_members.gd:113` (`archetype_for_sect`).
  - `src/gameplay/world/world_builder.gd:247-277` (`_step_sects` copies `marriage_policy` but not `archetype`).
  - `assets/data/world_history.json` `sects[].archetype`.
  - `assets/data/sects_members.json` `sect_archetypes`.
- **Affected sects:** tung_dao, phuong_minh, thoi_tinh, ham_nguyet, van_hac, xuyen_lam, vong_trieu, nhan_tran, tuan_tung, tam_kiem, suong_tung, chuc_ha.
- **Root cause:**
  - `archetype_for_sect` checks `sect.archetype` first, but that field never reaches the WorldDB sect record. Resolution therefore falls through to `doctrine`, then `sects_members.sect_archetypes`.
  - For these 12 sects the fallback disagrees with the archetype Phase B authored. Membership and rank dials run on the wrong archetype.
- **Minimal fix:** copy `"archetype": str(s.get("archetype", ""))` into the sect record in `_step_sects` (and in the fallen-sect branch around line 312). Alternatively, reconcile `sect_archetypes` to the authored values. Add one assertion to the existing world-builder test.

### P2-3 · Thiên Xu retune demoted 5 elders without moving their birth years
- **Where:** `assets/data/world_history.json` people tham_trung_binh, bien_chan_loi, nguy_thiet_luat, chu_tinh_khu, la_trung_tin (NA → Kết Đan stage 3); `assets/data/world_scripted_events.json` `swe_a7_45`.
- **Root cause:**
  - These five were demoted from Nguyên Anh to Kết Đan with their birth years unchanged. Under the KĐ 500-year lifespan (`cultivation_realms.json`) they have 20, 45, 85, 110 and 125 years left.
  - tham_trung_binh (age 480, 0.96 of lifespan) is `aged_old` but banded "mature".
  - `swe_a7_45` (year 1333) names la_trung_tin, who would be 508 then and almost certainly dead. The event has no `requires_alive` and no fallback role, so the chronicle can name a dead elder.
  - The 1207, 1223, 1224 and 1298 events naming chu_tinh_khu and nguy_thiet_luat are fine, because both are still alive then.
- **Minimal fix:** for the demoted five, either move their birth years later (so each has at least about 100 years left), or keep them at NA and trim Thiên Xu's NA count elsewhere. Add `requires_alive: ["la_trung_tin"]` plus a `fallback_actor` role (sect_successor or elder) to `swe_a7_45`.

### P2-4 · Phase A/B hand edits sit in generated files
- **Where:** `assets/data/world_history.json` (its `_doc` says it is exported by `tools/design/world/export_world.py` from `design/world/*.json` — "do not edit by hand") and `assets/data/world_continent.json` (`export_continent.py`).
- **Root cause:** Phase A/B edited the exported JSON directly; `design/world/*` is unchanged in the diff. Any re-run of the exporters silently erases the Phase A/B people, ties, grudges, legendary items, famous sites and routes.
- **Context:** this is pre-existing practice since 2026-12-10. It overlaps with `REVIEW-PHASE-D-OPUS.md` P2-3, but the Phase A/B blast radius is the largest.
- **Minimal fix:** either back-port the edits into `design/world/*.json`, or change the `_doc` and retire or guard the exporters (a refuse-if-target-newer check), so the hazard is explicit.

### P2-5 · `story_a8o_04` arranged-marriage writ for a sixteen-year-old ward
- **Where:** `st_a8o_04_1`: base `events_stories.json:184185` (choice label at 184250, "Gặp riêng cô cháu gái **mười sáu tuổi** nhà họ Ôn…"); EN overlay 32522-32537 ("Speak privately with House Ôn's **sixteen-year-old** ward before the hall locks"); VI overlay 29632.
- **Context:** the allied House Ôn elder asks the player whether a crimson marriage writ from the Tưởng house should be accepted for their "young ward" in exchange for repairing a bridge pier. The player is not a romance party; the choice is to weigh or avoid the writ.
- **Why P2, not P1:** this is not player romance, so it falls outside the A2 gate as written. But it depicts an in-world arranged marriage of a minor, which the engine's own marriage floor (`ROMANCE_MIN_AGE = 18`) forbids for every cast marriage. The string is pre-existing (present at `c9ffe10bf`, from `f806536b0`).
- **Minimal fix:** "eighteen-year-old" / "mười tám tuổi" in all three strings, or drop the age.

## P3 — polish / confirm intent

1. **tham_trung_binh visual band.** tham_trung_binh is banded "mature" with `aged_old=true`. Root cause: `world_builder.gd:1677-1685` (`_apply_social_fields`) fills "elderly" only when the band is empty. Fix: force `visual_age_band = "elderly"` when `aged_old` is set, or set the band in data.
2. **Tố Tâm Động lore contradicts the chronicle.** The place lore calls it Băng Tâm's "ancestral gate… in Hàn Sương Châu… snow cliffs". The chronicle puts the first seat at the desert pavilion Cựu Các (#3, region 8 Cô Yên Mạc; events C007, A114, N-bang_tam-01), and Hàn Sương Châu passes to Băng Tâm only in 498 (C099). Fix: reword to "a later refuge" or point it at Cựu Các.
3. **Calqued EN names in sibling SWE overlays (pre-existing).** Examples: `SWE-a7-06-a/b/c`, `SWE-a7-07-c` and `SWE-a7-16-a/b/c` use "Xiao-Yu Forest", "Red-Bean Manor", "Pear Blossom Hermitage". There are 107 records in total, unchanged from baseline. Phase A fix #6 fixed only the `-legacy` records. Fix: run the same Hán-Việt name pass over the sibling branches.
4. **Leader titles are not gender-aware.** In `assets/data/sects_members.json:175` ("Abbot") and `:179` ("Manor Lord"), with `sect_members.gd:47` (`leader_title_pair`), female heads of nhan_van (diep_to_quyen) and coc_vu (duong_hao_vu) are titled "Abbot", and female Trang heads "Manor Lord". The Am → "Abbess" case already shows the intended pattern. Fix: add `en_f` variants and pick by the leader's sex.
5. **`listening-rain-sutra` not taught by its signature sect.** `signature_sect` is thinh_vu, but `sects_teaching.thinh_vu` does not list it. Fix: add it to thinh_vu's teaching, or change `signature_sect`.
6. **Fallen-sect manuals taught by unrelated sects.** `sealed-cold-sutra` (`fallen_sect` ho_thien) is taught by le_hoa, and `red-wall-rebirth` (xich_thanh) by phan_vu. The lore gives no inheritance story. Fix: one lore clause each ("recovered from the Hồ Thiên ruin by…"), or drop the teaching entry.
7. **Kim Cốc founder age.** `thach_kim_coc` "died of old age (age 217)" while at peak Kết Đan, whose lifespan is 500. Fix: change the cause of death or the age.
8. **Kim Cốc names allude to a real figure.** Thạch + Kim Cốc + Lục (Minh) Châu (`luc_minh_chau`) mirror Shi Chong / Jingu Garden / Green Pearl. This is an Earth allusion under the no-real-world-IP direction. Fix: confirm the homage is intended, or rename one element.
9. **Earth gloss.** "Chinese yam" appears in chu_hoai_son's name gloss. Fix: use "mountain yam" (sơn dược).
10. **Peach Blossom Spring retelling.** Đào Nguyên Cảnh retells Tao Yuanming's story nearly beat for beat. A classical-allusion homage is acceptable, but confirm it.
11. **Hardcoded realm bonus.** `src/gameplay/world/inheritance.gd:212` gives kin `+ 1` realm in `_hereditary_clan_successor`. This breaks the data-driven rule. Fix: move it to `sects_members.json` or `economy.json` as a knob.
12. **Wonder custom names keyed by place only.** `src/gameplay/world/great_projects_catalog.gd:217-232` keys the custom name and lore only by `continent_id`, not by project kind. A later project of another kind at the same place would inherit the Wonder's name. Fix: key by `(continent_id, kind)`.
13. **Quán celibacy scope wider than the ruling.** cung_tinh, van_khoi, nhan_van and coc_vu are `celibate_strict` sect-wide (`interaction_rules.gd:613, 640`), which hides romance with about 62 single juniors. The council ruling scoped it to elders and abbots. Fix: confirm intent, or add a rank filter.
14. **`sect_restricted` is unused.** The policy is set on bang_tam and tam_kiem in data, but nothing in `src/` reads it. Fix: implement it, or delete the value.
15. **The actor's own celibate sect is not checked.** `is_romance_eligible` (`interaction_rules.gd:551`) tests only the **target's** sect policy. A player inside a `celibate_strict` sect can court freely. Fix: confirm this is intended (only the target's vow binds), or mirror the check.
16. **Event `tie_add` dao_lu bypasses the romance gates.** In `src/gameplay/events/event_resolver.gd`, a `tie_add` of kind dao_lu goes straight to `Ties.add_pinned` through TieTick: no age, elderly or vow gate, and no `marital_status` write. The status badge stays correct because `effective_marital_status` derives from ties. All 28 current users target adult, single, `romance_open` heroines, so this is latent. Fix: call `is_romance_eligible` (structural blocks only) before enqueueing.
17. **Cross-sect rank-parity outliers.** te_tu_to (chân truyền) ↔ bang_yen_toa (tông chủ), and hach_chu_lang (KĐ elder, 140) ↔ kha_tung_canh (chấp sự, Trúc Cơ, 65). These are legal, but confirm the intent.
18. **Possible double popup on entering Kết Đan.** `story_b6_01` and hook `ev_b6_01` both fire on entering KĐ. Fix: give one a `requires_not_flag` on the other, or move it to another trigger.
19. **Dead `SWE-*-legacy` overlay records (downgraded from the draft P1).**
    - `assets/data/l10n/{en,vi}/world_scripted_events.json` hold 10 records (`SWE-a7-06-legacy` … `SWE-a7-42-legacy`) with 48 raw `{fallback_actor}` tokens each. No code path ever looks them up.
    - Join audit: for all 72 branches of events with `fallback_actor`, the emitted id `"<chronicle.id>-legacy"` (`scripted_world_events.gd:1727-1729`, e.g. `SWE-a7-06-a-legacy`) and `Loc`'s second candidate `SWE-<ev_id>-<branch_id>` (`loc.gd:683-687`) both miss every overlay key: 0/72 hits in EN and VI.
    - So `_render_swe_chronicle` falls through to `_chronicle_inline_fallback` (`loc.gd:829-840`), which returns `data.text_en` / `data.text_vi`. Those already have the names bound from the base `legacy_summary_*` fields (`_bind_legacy_tokens`, lines 1687-1690). **Legacy chronicles render correctly today.**
    - The hazard: translators editing these overlay records will see no effect. If someone "fixes" the key scheme to match them, the raw token appears.
    - Fix: either delete the 10 overlay records, or key them per branch (`SWE-a7-06-a-legacy`, …) **and** add token substitution from `data_d.fallback_actor_name` in `_render_swe_chronicle`. Add a Loc render test for a legacy chronicle either way.

**Pre-existing, already logged elsewhere (not counted):** evidence `phase-a/01` shows a raw-VI chronicle line in the EN UI ("Thái Lê Tuyết trở thành trụ trì Lê Hoa Am.", A109). An EN overlay entry exists (`l10n/en/world_history.json:2010`, "…becomes abbess of Lê Hoa Am."), so the cause is the panel's render path, not missing data. It is already reported in `REVIEW-PHASE-A.md` item 2.

---

## Verified clean

**A1 – Romance gates (`interaction_rules.gd`, `interaction_service.gd`, `ties.gd`)**
- Structural blocks (hidden) and attainable gates (greyed) are separated correctly.
- `list_verbs` hides structural blocks.
- `_exec_bond` dao_lu sets `married` on both sides.
- The Song Tu scandal applies only to the `chinh` alignment and to non-spouses.
- `_ripple_clan_attitude` is deterministic (tie score, then stable hash, then id), and its knobs come from `npc_interactions.json`.
- `Ties.add_pinned` refuses kin and su_do dao_lu.
- Live data:
  - Marital status: 1357 single, 210 married, 122 vowed_widow, 114 solitary, 34 vowed, 14 widowed_open.
  - No `romance_open` person is elderly or non-single.
  - 155 living cast are under 18, and none is `romance_open`.
  - All 108 `CANON_OLD_CAST` are banded elderly.

**A2 – 18+ floor (structured data)**
- story_dl_07..12 heroines are 18–19.
- Timed arrivals are 18–24 at arrival (`born = arrival_year + born_offset_years`).
- All 12 courtship arc actors are 18+.
- Other number hits ("fifteen spirit stones", "the fifteenth wave", "mười lăm năm") are false positives.

**A3 – WorldBuilder foreign keys**
- 34/34 master ties are valid: no gap under 15 years, no conflict with `people.master`, and 0 `people.master` issues.
- 34/34 legendary items match exactly one `items_named.legendary_key`: 16 held (all holders alive) and 18 lost.
- All lost items resolve to a place: 14 by slot or place; tram_sa_kich and thanh_suong by tile; thiet_ma_phu and phu_tang_chi via famous-site places.
- `phi_tuyet` / `hs-phi-tuyet` point to place 1394 (Phase A fix #1 landed).

**A4 – Origins, routes, clans, famous sites**
- `origins.tong_mon` lists 50/50 unique sects with 0 seat, region or alignment mismatches.
- 5 ma sects, with `minor_sects` alignment in sync.
- 20 new routes: 25 km per tile, lane cost 0.04/km, 0 isolated settlements, one connected component of 654 places.
- 3 ghost clans (#86, #57, #60) with 6 kinsmen each, varied marital states and `clan_id` set. Clan rivalries are reciprocal.
- 14 famous sites, all with region > 0 and no dev notes.
- The 3 former-seat retreats are reworded and sit 2–4.5 tiles from their old seats.

**A5 – Di Nguyện**
- 10 legacy events have fallback roles and EN/VI legacy text.
- Actor resolution is deterministic with no RNG (rank, then realm, then stage, then id).
- Remapped actors carry through to ties, technique dissemination and people refs.
- Phase A fixes #5 ("thay cố am chủ") and #6 (Hán-Việt names in `-legacy` strings) landed.
- Chronology scan: 20 flags, all legitimate (birth-year and memorial references).

**B1 – Marriages and geopolitics**
- 105 dao_lu couples, 12 of them cross-sect.
- 0 couples with a dead partner, same sex, kin, master/disciple, under 18, wrong status, a celibate sect, polygamy or the same surname. 0 married people without a tie and 0 widows without a late spouse.
- `thich_mac_sao ↔ tuong_ngoc_can` is removed (fix #4 landed).
- The tuong_ngoc_can / on_the_hoanh kin tie is uncle and niece via on_thuc_ha, consistent with the prose. The council's co-parent premise was wrong; the data is fine.
- kha_trieu_phi quotes "old Lạc Hà river-odes" (fix #5 landed).
- NA total is 35 (thien_xu 10); Hóa Thần total is 3.
- 30/30 cities are populated; 50/50 sects have a doctrine and an archetype.
- 16 grudges with no duplicate pairs; 8 low-loyalty vassals.
- All 20 new people have `cast_builds`.
- 0 LEFT/RIGHT, 0 duplicate wants, 0 "— and to meet".

**B2 – Dialogue**
- `address_table.dao_lu` has VI phu quân / nương tử / lang quân / hiền thê / tri kỷ, and EN My husband / My wife / Beloved.
- dao_lu refusals at `close` are reachable.
- 36 new `world_flag_lines`; every required flag appears elsewhere in data.
- Ghost-clan and dinh_van_tac person lines exist.
- `social_status.*` ui_terms exist in EN and VI.

**B3 – Sects, manuals, Wonders, place lore**
- 15 suffix titles.
- `sects_teaching`: 50×3 entries with 0 broken refs.
- `items_cong_phap`: 61 lore edits, 50 `signature_sect` and 11 `fallen_*` entries, all present in the EN overlays.
- 12 Wonders, all valid (EN/VI name and lore, kind, founder, stage ≤ max).
- `world_place_lore`: 1494 base/EN/VI records with 0 missing; the VI record for #1394 exists (Phase B fix #2 landed).

**B4 – Glossary**
- 84 terms, all `wiki_enabled` with content.

**B6 – Hooks and stories**
- 48 new hook templates on registered hooks, all with EN and VI.
- 12 `story_b6` stories with 36 events: EN and VI complete, no dangling stages, no token mismatches.

**UI code**
- `codex.gd` Phase B fix #1 landed: the book-level `effect` is no longer copied. Evidence `phase-b/02` shows "Effect: Relics, artifacts, and storied gear…" and the 22-entry count.
- `item_card_view.gd`: provenance stamp, set story and materials lore (evidence `phase-b/02`: "Set: … · Held by …", "First recorded: Year 1202").
- `way_glimpse_modal.gd`: `dao_quote` epigraph (evidence `phase-b/03`).
- `game_menu.gd`: chrome labels, with `ui.menu.back` and `ui.menu.copy_seed` in en.po and vi.po (evidence `phase-a/02`: "Back", "Copy seed").
- `character_window.gd`: SocialStatusBadge (evidence `phase-a/01`: "Vowed Celibate").
- Sect window titles (evidence `phase-b/01`: "Pavilion Master (Các Chủ)").

## Not verified

- **No runtime:** Godot and GdUnit4 were not launched per the brief. The legacy-chronicle conclusion (P3-19: renders correctly) rests on code reading plus an id-join audit, not a rendered screenshot.
- **Evidence screenshots** were viewed only for what they show. Header contrast in the dark theme was not measured, and the codex count is shown but was not cross-checked against data.
- **Flag writers:** that every `world_flag_lines` flag is actually *set* at runtime was not traced. They were only confirmed to exist in data.
- **`propose_dual_cultivation :warm` refusals:** reachability under band-dropping refuse effects was not fully traced.
- **Place-lore geography prose** (sea or coast words on inland places) was sampled, not exhaustively judged.
- **UI diffs not fully read:** `codex_window.gd`, `way_graph_view.gd`, `tooltip_layer.gd`, `map_screen.gd`, `places_panel.gd`.
- **SWE legacy headlines in popups:** headlines are bound at emit time and not overlay-resolved. No popup reading the dead overlay `headline` field was found, but the news and popup surfaces were not traced end to end.
- **`zh_CN`** is excluded by standing project rule.
- **Phase C/D-only items** are deferred to `REVIEW-PHASE-C-OPUS.md` / `REVIEW-PHASE-D-OPUS.md`.
