# Phase D Adversarial Swarm Council Review — *A Thousand Daos*

**Date:** 2026-12-13  
**Reviewing Body:** 5-Seat World Content Polish Council (`@data-sleuth`, `@xianxia-critic`, `@world-architect`, `@player-advocate`, `@council-scribe`)  
**Scope Audited (Read-Only):** All 5 Phase D lanes (`D1`–`D5`) — `dialogue_voice.gd`, `npc_dialogue_lines.json` (+ EN/VI), `cast_life_events.json` (+ EN/VI), `world_continent.json` 28 named routes (+ EN/VI), `game_query.gd`, `map_screen.gd`, `places_panel.gd`, `assets/l10n/ui/{en,vi}.po`, `crafting_diagrams.json` (+ EN/VI), `l10n/{en,vi}/items_named.json` (754/754), `character_window.gd`, `events_templates.json` (+ EN/VI), `events_hooks.json`, and `quest_templates.json`.

---

## Overall Verdict: **`PASS WITH FIXES`**

Phase D is the **cleanest, highest-craft finish of the entire 4-phase World Content Polish campaign** — **ZERO P0 defects** across all 5 lanes (`D1`–`D5`). The 16 `story_dl_` heroine romance/dual-cultivation voices, `court_03` `xuất am hoàn tục` departure framing, 28 classical Hán-Việt named routes, 50/50 formation diagram lineages, 754/754 named-item provenance stamps, and 60 upgraded event 3rd choices all read with genuine *Phàm Nhân Tu Tiên* dignity and pass every schema, token, l10n, and stone-free safety invariant.

Only **1 P1, 3 P2, and 2 P3** surgical fixes remain before external cross-provider sign-off.

---

## 1. Prioritized Fix List (P0 → P3)

### P0 — Critical Blockers
*None (`0` P0 defects found across D1–D5 data, code, l10n, or PO files).*

---

### P1 — Must-Fix Before External Gate (Architecture / Cache Correctness)

| # | Lane | Target File(s) & Lines | Verified Defect | Exact Fix Required |
|---:|---|---|---|---|
| **1** | **D1** | `src/gameplay/interaction/dialogue_voice.gd:104, 786-797` | **ADR-0006 / AC-GL-30 Violation & Cross-Instance Cache Poisoning:** Introduces an unkeyed **`static var _wh_name_by_key: Dictionary = {}`** populated once (`if _wh_name_by_key.is_empty():`) and never invalidated if a different `GameData` instance is passed (e.g., a unit test or mock `GameData` running first poisons `_wh_name_by_key` for the rest of the process!). Contrasts with `game_query.gd:1225`, which properly keys on `gd.get_instance_id()`. | Key the cache on `gd.get_instance_id()` (or store it on `gd` metadata, resetting when instance ID changes) so switching `GameData` instances invalidates cleanly. |

---

### P2 — Consistency & UX Polish (Fix Alongside P1)

| # | Lane | Target File(s) & IDs | Verified Defect | Exact Fix Required |
|---:|---|---|---|---|
| **2** | **D1 + D2** | `assets/data/l10n/en/npc_dialogue_lines.json` (24 lines) + `assets/data/l10n/en/cast_life_events.json` (`court_03` Stage 2) | **`han-viet-terminology.md` Breach on 24 D1 EN Lines + 1 `court_03` Stage 2 Line:** 24 newly added D1 EN heroine/elder lines (`bach_ngung_lo`, `to_cam_loan`, `tan_tuyet_cam`, `tham_tich_vu`, `to_ngan_tuyet` + elder greetings) translate sect/hall proper suffixes into English (`Băng Tâm Pavilion` ×8, `Bắc Thần Hall` ×5, `Phượng Minh Palace` ×2, `Thính Vũ Tower` ×2, `Bình Thủy Sect`, `Thúy Vi Sect`, `Mục Vân Manor`, `Vermilion Pavilion`, etc.), and `court_03` Stage 2 EN writes `"Pear-Blossom Hall"` — inconsistent with `memory/han-viet-terminology.md` (already enforced across Phases A–C and D3–D4!). | Restore canonical Hán-Việt proper names (`Băng Tâm Các`, `Phượng Minh Cung`, `Thính Vũ Lâu`, `Bình Thủy Môn`, `Thúy Vi Tông`, `Mục Vân Trang`, `Bắc Thần Điện`, `Lê Hoa Điện`, etc.) across all 24 D1 EN lines and `court_03` Stage 2 EN. |
| **3** | **D4** | `src/ui/windows/character_window.gd:2345-2353` (`_sect_rank_label`) | Passes **`null` for `gd`** into `SectMembers.leader_title_for_sect(null, sname, ...)` — bypassing data-driven title overrides in `sects_members.json` and forcing hardcoded suffix matching — and calls `title.to_lower()` on English titles, clashing with Title-Case `Pavilion Master (Các Chủ)` in `sect_window.gd`. | Pass live `gd` into `SectMembers.leader_title_for_sect(...)` and keep Title Case consistent with `sect_window.gd`. |
| **4** | **D3** | `src/ui/windows/places_panel.gd:1470-1505` (`_row_tooltip`) | **Tooltip Density on Multi-Feature Hubs:** On stacked hub rows (`#42 Thu Trì Thành`, `#35 Trường Vân Thành` carrying Great Project + Black Market lore + Feature lore + up to 2 Named Routes), concatenating full 2-sentence lore paragraphs for *both* named routes produces a towering hover card. | Keep `name (gloss)` for both named routes, and render full `lore` **only for the direct route** (or suppress second-route `lore` when Black Market/Feature lore is already present). |

---

### P3 — Minor Polish & Micro-Performance

| # | Lane | Target File(s) & IDs | Verified Defect | Exact Fix Required |
|---:|---|---|---|---|
| **5** | **D1** | `assets/data/npc_dialogue_lines.json` + `l10n/{en,vi}/npc_dialogue_lines.json` (`married:blunt` greeting) | **Location Echo:** `"lát nữa {self} còn phải về {place} kẻo {spouse} lại cằn nhằn..."` tells the player the NPC must *"go back to `{place}`"* — the exact place they are already standing in! | Replace `"về {place}"` → `"về tĩnh thất"` / `"về phủ"` (EN: `"head back to our courtyard"` / `"head back home"`). |
| **6** | **D1** | `src/gameplay/interaction/dialogue_voice.gd:862` | When `late_dao_lu` is a pruned runtime person ID (`p_*`) absent from `db.peek_record("people", ldl)` and `_wh_name_by_key`, L862 runs an unnecessary `O(N)` `db.find("people", ...)` scan checking `cast_key == ldl` on every greeting. | Guard with `if not ldl.begins_with("p_"):` before running the `cast_key` scan. |

---

## 2. Confirmed Phase D Wins (Verified Across Data, Code & Voice)

1. **D1 — 16 Distinct `story_dl_` Heroine Voices & Safe Spouse-Aware Elders:** All **16/16** heroines (`256` EN+VI lines, `0` duplicates, `0` bad tokens, `0` Earth/Pinyin leaks) sound unmistakably distinct — `tan_tuyet_cam`/`bach_ngung_lo`/`to_ngan_tuyet` maintain authentic `Băng Tâm Các` restraint (*"lấy tĩnh chế động"*, *"tĩnh tọa đối diện, lấy cầm âm định nhịp mà dẫn khí"*), `ve_tinh_han` & `hua_thanh_dao` radiate centuries-deep `Nguyên Anh` gravitas, and `trieu_xich_ha`/`to_cam_loan`/`tham_chieu_anh` carry vivid personal imagery. All **14/14** married/widowed elders + **18/18** generic tone buckets pass `world_history.json` parity, and `_clean_late_spouse_label` was simulated across all **136** living widows with **0** awkward non-name leaks (unnamed widows `on_thuc_ha` & `sam_van_nuong` cleanly skip `{late_spouse}` templates).
2. **D2 — Dignified `court_03_glacier_cairn` Departure Framing:** `Đá Mài Ngoài Cổng Am` / `Trả Áo Xuất Am` honors `Lê Hoa Am`'s `celibate_strict` precepts and Abbess `Thái Lê Tuyết` across base + EN + VI (`8/8` keys) with **0** mechanical drift and **0** Earth/Pinyin leaks across all 12 `courtship_arcs` + `ta_tuyet_ngan`.
3. **D3 — 28 Classical Named Routes & Clean Live Locale-Safe UI:** All **28/28** named routes (`14 trunk`, `8 road`, `6 lane`) sit on valid existing edges (`0` dangling, `0` duplicate pairs, `28/28` valid CJK `name_han`, all `6/6` sea lanes verified `coast=True`, `28/28` EN+VI + `.po` keys cleanly parameterized). `game_query.gd` `_named_routes_index` is **100% ADR-0006 compliant** (`s._read_cache` keyed by `[active_loc_code, gd.get_instance_id(), routes_arr.size()]`), and `places_panel.gd` `refresh_locale()` re-resolves cleanly on live EN ↔ VI switches.
4. **D4 — `50/50` Diagram Lineages & `754/754` Named-Item Provenance:** **50/50** `crafting_diagrams` carry school-lineage `origin` stamps (`0` Earth/Pinyin leaks, `0` conflicts with `sects_teaching.json`) rendered cleanly in `CharacterWindow` (`FormationOrigin` `12pt` `#C9B896` + hover tooltip). All **754/754** `items_named` carry non-empty `name`, `lore`, and `provenance` in EN+VI (`445/445` `set_id` intact, `0` exact duplicate lores, `max 4-word stem = 2`).
5. **D5 — 60 Meaningful Event 3rd-Choice Upgrades & Cleanups:** **60/60** upgraded `events_templates` retain an **unlocked, stone-free** choice (`0` stone-locks), **0** stale EN/VI l10n, **0** numeric outliers (`>500`), and genuine varied trade-offs (`khi_huyet+tu_vi`, `tam_ma+tu_vi`, `relationship+tam_ma`, etc.); **0** remaining string realm checks; `quest_templates.json` `_doc` matches exact `225` breakdown (`24/54/109/38`).
