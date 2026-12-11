# Polish Audit 04 — Narrative Visibility, Prose Craft & Trilingual (`vi` / `en` / `zh_CN`) Localization

- **Auditor:** `@narrative-l10n-auditor`
- **Date:** 2026-12-11
- **Repo Baseline:** `main` HEAD `8341933b7` (post Acts I–XI, Buildcraft Sprints 1–5, Audio/VFX, Map UX & Paradox Rosewood UI/UX overhauls)
- **Live L10n Gate Baseline:** `python -I tools/l10n/lint_strings.py` -> `ok=True C_ui(vi)=1.0000 C_ui(en)=1.0000 C_data(vi,P0)=1.0000 C_data(en,P0)=1.0000 required_keys=3854 required_p0=13375 catalogs(en=4902, vi=4902) violations=0` (green **only** because CI checks key non-emptiness and `locale == "vi"` branches, missing language-identity leaks, `_is_en()` branches, and `zh_CN` drift).

---

## Executive Summary (Top 3 Takeaways)

1. **Green L10n CI Masks Severe Trilingual Language Leaks Across All Three Locales (`en`, `vi`, `zh_CN`):**
   - **English players** hit **raw Vietnamese** in `31/32` core legacy seasonal pulses (`44.7%` of all pulse weight, including all 4 *Cơ Duyên* and 3 *Tiền Kiếp* pulses), the core Dao Glimpse cultivation event (`ev_dao_glimpse_insight`), the **post-duel Mercy prompt** (`ui.centre.*`), and the Season Summary's hardcoded `"[tin đồn] "` lines (`game_session.gd:1407`).
   - **Vietnamese players** hit **`5,342` raw English data strings** (`98.2%` of province lore, `94.8%` of item set stories, `74.3%` of cast appearances, `689` machine-prefixed `"Hiệu ứng chiến đấu: <English>"` combat effects, `1,813` EN-first Đạo Đồ node names, all `8` Wiki guides) plus **`642` English/hybrid UI strings in `vi.po`** (`13.1%` of the catalog, e.g. `"Tất cả-In Bid"`, `"Phẩm giai and slots"`).
   - **Simplified Chinese (`zh_CN`) players**—live in Settings—face **`23,668` unsynced entries** (`24,111` missing overlay keys, **`2` completely missing Act XI Tribulation files**, `86` missing `.po` keys) **plus** `65` hardcoded `_is_en()` 2-branch UI switches (`QuestsWindow`, `NewsWindow`, `CodexWindow`, `SuccessionScreen`, etc.) that fall back to Vietnamese, **and** a runtime bug in `Loc.render_chronicle()` (`loc.gd:535`) that never reads `world_scripted_events` or `cast_life_events` overlays even once translated.

2. **A Huge Share of Authored Living-World Content Is Structurally Buried Behind Caps, Weight Skews, and Suppression Bugs:**
   - Act VII–VIII expanded the living world to `330` stories, `845` hooks, `194` pulses, `242` SWEs, `154` CastLife scenarios, and `310` reactive `world_flag_lines`. Yet `GameQuery.event_news(s, limit=50)` caps the entire world feed to 50 unpaginated rows (`~85%+` of a 100-year world's `400–600+` newsworthy events roll off unseen), `MapScreen` has zero unread-news indicator and a broken `_attach_news_gp_links()` layout cast (`map_screen.gd:10929`), **`542/551` (`98.4%`) named NPCs are blocked from speaking `world_flag_lines` on `news`** (`dialogue_voice.gd:378`), and legacy pulses outweigh Act VII's `138` new pulses by **`5.4×`** (`avg_w 11.56` vs `2.15`).

3. **Reference Surfaces (`Wiki`, `Codex`, `Lock Hints`, Non-Flagship Ways & `36` Spirit Beasts) Have High-ROI Polish Gaps Despite Strong Core Craft:**
   - Good news first: **Sprint 2–3's `+65` named items (`731/731`), `+30` combat arts (`664/664`), and Act X's herbs/pills/formations/treasures all have `100%` VI/EN provenance lore**, and `world_place_lore` (`1,494/1,494`) is cleanly rendered in `TextPanel` (`text_panel.gd:1980`).
   - Remaining polish gaps: `WikiData` ignores Tier-2 `ui_terms` overlays (`wiki_data.gd:195-228`) and lacks guides for **8 major shipped systems** (Tribulation, Talismans, Beasts/Insects, Refining, Stances/Wards, Great Projects, Ties/Mercy, Succession/Codex); `36/36` named Spirit Beasts have **zero** Tier-2 L10n overlay records (`0/36`); `58` EN / `23` VI `.po` strings leak internal GDD jargon (`cave-abode.md`, `AC-EV-36`, `#30`, `B_remaining`, `Formula A/G`); `67` `visible_when_locked` choices lack hints (and all `667` bypass overlays); and `189/301` non-flagship Dao Ways share an identical 4-choice zero-combat stat-check skeleton.

---

## Summary Matrix

| ID | Severity | Area | Cost / Effort | Headline |
|---|---|---|---|---|
| **NL-01** | **P0** | EN L10n | `$0 in-repo` or `[API ~$0.15]` · `S` | `31/32` core legacy pulses (`44.7%` pulse weight), `ev_dao_glimpse_insight`, & `25` `en.po` keys (incl. Mercy prompt) render raw Vietnamese in EN |
| **NL-02** | **P0** | UI L10n / CI | `$0 in-repo` · `M` | `65` hardcoded `_is_en()` / `begins_with("en")` switches across `9` scripts evade `lint_strings.py`, breaking `zh_CN` & bypassing `en.po` |
| **NL-03** | **P0** | Chronicle / HUD | `$0 in-repo` · `S` | Season Summary hardcodes `"[tin đồn] "` + raw VI `ev.text`; `Loc.render_chronicle()` never loads `world_scripted_events` / `cast_life_events` overlays for `zh_CN` |
| **NL-04** | **P1** | `zh_CN` Sync | `[API ~$11.19]` · `S` | `zh_CN` lags by `23,668` strings (`24,111` overlay keys, `2` missing Act XI Tribulation files, `86` `.po` keys); exceeds `3M` Tier-1 Batch cap without chunking |
| **NL-05** | **P1** | VI L10n | `[API ~$3.50]` · `M` | `5,342` raw EN data overlay strings + `642` EN/hybrid `vi.po` UI strings + `1,813` EN-first Đạo Đồ node names leak into Vietnamese |
| **NL-06** | **P1** | Living World | `$0 in-repo` · `M` | `NewsWindow` 50-item unpaginated cap, zero unread cue, broken GP jump links (`map_screen.gd:10929`), and `542/551` named NPCs blocked from `world_flag_lines` on `news` |
| **NL-07** | **P1** | Wiki / Guides | `$0 in-repo` · `M` | `WikiData` ignores Tier-2 `ui_terms` overlays (stuck in EN for VI/`zh_CN`) and lacks guides for `8` major shipped systems |
| **NL-08** | **P1** | Event Visibility | `$0 in-repo` · `M` | `5.4×` pulse weight skew buries Act VII's `138` new pulses; `239/330` stories bottlenecked on `on_arrive` + narrow region/cast gates without in-game leads |
| **NL-09** | **P2** | Lock Hints | `$0 in-repo` · `S` | `67` `visible_when_locked` story choices lack authored hints; all `667` lock hints live inline in base JSONs (`0%` `zh_CN` coverage) |
| **NL-10** | **P2** | Prose Polish | `$0 in-repo` · `S` | `58` EN & `23` VI UI strings leak internal GDD filenames, AC IDs, and formula symbols (`cave-abode.md`, `AC-EV-36`, `#30`, `B_remaining`, `Formula G`) |
| **NL-11** | **P2** | Codex / Canon | `$0 in-repo` · `M` | `36/36` named Spirit Beasts lack L10n overlays (`0/36`); Codex Secrets/Beasts/Cast expose raw IDs; `30` token mismatches; `Narrator._talk_template` hardcodes VI + male pronoun |
| **NL-12** | **P2** | Ways & Meta | `$0 in-repo` · `M–L` | `189/301` non-flagship Dao Ways share an identical 4-choice zero-combat skeleton; Achievements (`40`) omit Act X/XI & Great Projects; `14` EN short labels bloat `2.6×–3.9×` |

---

## Ranked Findings

### NL-01 — `31/32` Core Legacy Pulses (`44.7%` of All Pulse Weight), `ev_dao_glimpse_insight`, and `25` `en.po` Keys (Including Post-Duel Mercy) Render Raw Vietnamese in English
- **Severity:** `P0`
- **Player Impact:** An English-language player hits raw Vietnamese walls of text in the very first years of play—on nearly half of all seasonal pulse encounters, on the pivotal Dao Glimpse cultivation breakthrough event, on every post-duel Mercy decision (`Spare` vs `Execute`), and on empty News/Quest screens.
- **Concrete Evidence:**
  - `assets/data/l10n/en/events_templates.json`: **`31 / 194`** records (`31 / 32` legacy templates) are 100% identical to `assets/data/l10n/vi/events_templates.json` (`41–62` untranslated VI prose fields). Affected IDs include high-frequency early-game and mechanic-critical pulses: `lao_gia_ban_thao` (`w=10`), `cuop_tu_chan_duong` (`w=10`), `linh_thao_hoang_da` (`w=12`), `dong_phu_co` (`w=6`), `yeu_thu` (`w=10`), `don_ngo` (`w=5`), `dong_mon_nho_giup` (`w=8`), `bi_canh_mo` (`w=4`), `dau_gia_nho` (`w=6`), `tam_ma_xam_nhap` (`w=6`), `co_nhan` (`w=6`), `thuong_nhan_bi_nan` (`w=7`), `linh_can_qua_chin` (`w=2`), all 4 Fortuitous Encounter pulses (`co_duyen_chi_diem` `w=15`, `co_duyen_linh_duoc` `w=40`, `co_duyen_di_dan` `w=45`, `co_duyen_ngo_dao` `w=50`), all 3 Past-Life pulses (`tien_kiep_co_nhan` `w=12`, `tien_kiep_cuu_thu` `w=10`, `tien_kiep_di_vat` `w=10`), `loan_collection`, `provoke_duel`, `threat_ambush`, and 5 `on_talk_*` hooks. Combined weight = **`370 / 827` (`44.7%`)** of the entire pulse pool.
  - `assets/data/l10n/en/events_cultivation.json`: `ev_dao_glimpse_insight` (`text` and `log`) is 100% raw Vietnamese (`"Giữa lúc tĩnh tọa cảm ứng thiên địa linh khí..."`).
  - `assets/l10n/ui/en.po`: **`25`** VI-dominant strings remain untranslated in English, notably:
    - `ui.centre.a_bai_tran_nguoi_chon_tha_mang_hay_ket_lieu`: `"{p0} đã bại trận. Ngươi chọn tha mạng hay kết liễu?"`
    - `ui.centre.giu_lai_tinh_mang_oi_thu_ghi_dau_an_oan_spar` & `ui.centre.oan_tuyet_sinh_co_cua_oi_thu_ghi_vao_su_ky_t` (Mercy tooltips)
    - `ui.centre.khong_the_chon`: `"Không thể chọn: {p0}"`
    - `ui.news.chua_co_tin_tuc_moi_tu_nguoi_quen_hoac_su_ki`, `ui.news.chua_giai_mat_thien_bi_su_nao_trong_kiep_nay`, `ui.news.ghi_nhan_bien_co_cua_nhan_vat_a_quen_biet_su`
    - `14` `ui.quests.*` keys (`ui.quests.a_u_uy_thac_ang_lam`, `ui.quests.bo_uy_thac_khong_phat`, `ui.quests.canh_bao_gap_han_chi_con_mua_nhung_cac_buoc`, etc.).
- **Root Cause & Fix Sketch:** `tools/l10n/backfill_en_overlays.py` only scanned `events_stories.json` and `events_hooks.json`, never `events_templates.json`, `events_cultivation.json`, or `en.po`; and `tools/l10n/lint_strings.py` only checks key existence, not language identity. Translate the `31` pulses + `ev_dao_glimpse_insight` + `25` `en.po` entries (strictly keeping English + Hán-Việt convention), and add a VI-diacritic prose guard for `en` catalogs/overlays to `lint_strings.py`. **[`$0 in-repo` hand-authored or `[API ~$0.15]` via Gemini Batch · Effort: `S`]**
- **Cross-Lane Links:** `@loop-feel-auditor` (first-10-minutes EN onboarding & post-duel Mercy readability), `@tech-release-auditor` (L10n CI gate enhancement).

---

### NL-02 — `65` Hardcoded `_is_en()` / `begins_with("en")` 2-Branch Locale Switches Across `9` Production Scripts Evade `lint_strings.py`, Breaking `zh_CN` and Bypassing `en.po`
- **Severity:** `P0`
- **Player Impact:** Switching the game to Simplified Chinese (`zh_CN`) causes major windows (`Quests`, `News & Chronicles`, `Codex`, `Succession`, `Companion Material Picker`, `CentreWindow` check/cost strips, `Beasts`, `Tribulation`, and NPC `news` rumours) to display hardcoded Vietnamese headers, tabs, buttons, and stat labels—and English mode bypasses `en.po` & `en_PSEUDO` pseudo-localization.
- **Concrete Evidence:**
  - `tools/l10n/lint_strings.py:41-43` defines `BANNED_LOCALE_BRANCH_RE` strictly for `locale == "vi"` / `begins_with("vi")`, completely missing `begins_with("en")` and `_is_en()`.
  - Exact production hit counts (`65` switches across `9` files):
    - `src/ui/windows/quests_window.gd` (**27 hits**, e.g. L47–54 `"Quests" if _is_en() else "Ủy thác"`, L189 `"Decline" if _is_en() else "Từ chối"`, L194 `"Accept" if _is_en() else "Nhận ủy thác"`, L318 `"Budget: %d LT" if _is_en() else "Quỹ còn: %d LT"`, L557 `"Abandon" if _is_en() else "Từ bỏ"`, L692 `"%d seasons" if _is_en() else "%d mùa"`).
    - `src/ui/windows/news_window.gd` (**9 hits**, e.g. L30–37 `"News & Chronicles" if _is_en() else "Tin Giang Hồ & Bí Sử"`, L195–199 `"Uncovered Chronicles (%d)" if en else "Bí sử đã giải mật (%d)"`, L240, L304, L359–361, L396–404).
    - `src/ui/windows/succession_screen.gd` (**9 hits**, e.g. L388 `"Epitaph Scroll" if _is_en() else "Bia Mộ"`, L1010 `"Destiny Perk Options" if _is_en() else "Lựa Chọn Thiên Mệnh"`).
    - `src/ui/windows/codex_window.gd` (**8 hits**, e.g. L45–79 `_codex_root_title()` and all 11 `_book_display_name()` branches `"Recipes" if en else "Đan & Khí Phương"`, `"Items" if en else "Danh Bảo"`, etc.).
    - `src/ui/windows/companion_material_picker.gd` (**6 hits**, L434, 571, 725, 955–961).
    - `src/ui/windows/centre_window.gd` (**3 hits**, L668, L1040–1061 `_stat_label()`, L1064–1095 `_format_always_costs()`—plus L1029–1037 `_situation_label()` hardcodes `"Chủ động (foreseen)"` for all locales!).
    - `src/ui/windows/beasts_window.gd:808` (**1 hit**), `src/ui/windows/tribulation_screen.gd:567` (**1 hit**), `src/gameplay/interaction/interaction_service.gd:2541` (**1 hit**, `prefer_en` on shared scripted world news).
- **Root Cause & Fix Sketch:** During the Paradox Rosewood UI overhaul, authors noticed untranslated VI strings in `en.po` (see `NL-01`) and worked around them via inline `_is_en()` ternaries instead of fixing `en.po`. Replace all `65` branches with `_t(...)` / `LocaleFormat` lookups (first fixing the underlying `en.po` keys from `NL-01`), and extend `BANNED_LOCALE_BRANCH_RE` in `tools/l10n/lint_strings.py:41` to ban `begins_with("en")`, `== "en"`, and `func _is_en`. **[`$0 in-repo` · Effort: `M`]**
- **Cross-Lane Links:** `@ui-visual-auditor` (Rosewood windows chrome), `@tech-release-auditor` (`lint_strings.py` CI gate).

---

### NL-03 — Season Summary Hardcodes Raw Vietnamese `"[tin đồn] "` + Unlocalized `ev.text`, and `Loc.render_chronicle()` Never Loads `world_scripted_events` or `cast_life_events` Overlays for `zh_CN`
- **Severity:** `P0`
- **Player Impact:**
  1. Every season end, English and `zh_CN` players see raw Vietnamese rumours (`"  [tin đồn] <Vietnamese event text>"`) directly inside the Season Summary popup (`CentreWindow.show_summary()`), because `GameSession._news_lines()` embeds `ev.text` (which SWE/CastLife store in Vietnamese) instead of letting `Loc.render_chronicle()` render by active locale.
  2. Even after running a `zh_CN` batch translation pass, **all `242` Scripted World Events and `154` CastLife scenarios will still render in English/Vietnamese under `zh_CN`** because `Loc.render_chronicle()` never consults the `world_scripted_events` or `cast_life_events` overlay domains!
- **Concrete Evidence:**
  - `src/gameplay/session/game_session.gd:1403-1408`:
    ```gdscript
    func _news_lines(news: Array, limit: int = 3) -> Array:
        ...
        for eid in news.slice(-limit):
            lines.append("  [tin đồn] " + str(db.get_record("events", eid).get("text", "")))
    ```
    (`game_session.gd:1395` right above it also appends hardcoded English `"  Your sect's treasury could pay only %d of your %d linh thạch stipend."`!)
  - `src/ui/greybox/map_screen.gd:4031-4038` forwards `result.lines` verbatim into `_centre_summary()`.
  - `src/gameplay/world/scripted_world_events.gd:1291-1304` and `src/gameplay/world/cast_life_engine.gd:1489-1501` emit `ev.data` with `"scripted_event_id"` / `"branch_id"` / `"cast_life": true` and **only** `text_vi`/`text_en`/`headline_vi`/`headline_en` (and Vietnamese `body` in `ev.text`).
  - `src/ui/l10n/loc.gd:509-539` (`render_chronicle`) checks `text_key` -> `"world_generation"`, then `authored_id` -> `resolve_data("world_history", authored_id, "text", base_hist, "vi")`, and **never** checks `"world_scripted_events"` or `"cast_life_events"`.
- **Root Cause & Fix Sketch:**
  1. Return `news_event_ids: Array` (or structured `{event_id}` entries) from `GameSession` and have `MapScreen._on_turn_done()` format each via `_t("ui.summary.rumour_prefix") + _loc().render_chronicle(ev)` (matching how Great Project events are already rendered at `map_screen.gd:4033`).
  2. In `src/ui/l10n/loc.gd:526-538`, check `data_d.get("scripted_event_id")` -> `world_scripted_events` overlay and `bool(data_d.get("cast_life", false))` -> `cast_life_events` overlay (with runtime token substitution for CastLife actors/places) before falling back to `world_history`. **[`$0 in-repo` · Effort: `S`]**
- **Cross-Lane Links:** `@loop-feel-auditor` (season-end summary clarity & locale integrity).

---

### NL-04 — Live `zh_CN` Locale Lags by `23,668` Entries (`24,111` Missing Overlay Keys, `2` Missing Tribulation Files, `86` Missing `.po` Keys) and Exceeds the `3M` Tier-1 Batch Cap Without Chunking
- **Severity:** `P1`
- **Player Impact:** `zh_CN` is enabled as a first-class language option in `assets/data/l10n_config.json`, yet roughly **30%** of the live game's prose and recent systems—including **100%** of Act XI Heavenly Tribulation, **95%** of seasonal pulses, **74%** of quests, **72%** of NPC dialogue, **58%** of stories, **75–89%** of Act X herbs/pills/formations/treasures, **100%** of Act IX provenance lore for arts & techniques, and the Music Player / Fight Log UI—falls back to English/Vietnamese when playing in Chinese.
- **Concrete Evidence:**
  - Dry-run of `python -I tools/l10n/translate_zh_batch.py plan --changed-only`:
    - `Entries: total=79,159 (ui=4,902, data=74,257 across 43 overlays)`
    - `Breakdown: to_translate=23,668, passthrough=4,397, cached_skipped=51,094`
    - `Requests: 309 (batch_size=80)` | `Tokens (est): input=3,793,072 | billed output=2,225,736`
    - `Batch cost: ~$11.1913 USD / ~€10.2960 EUR (50% off Live)`
    - **Operational trap:** `3,793,072` est. input tokens **exceeds** the `3,000,000` Tier-1 concurrent Batch token cap documented in `docs/gemini-ultra-workflows.md:16,118`.
  - Exact missing `zh_CN` file & key audit (`assets/data/l10n/zh_CN/` has `41/43` files; `assets/l10n/ui/zh_CN.po` has `4,816/4,902` keys):
    - **Completely missing files (`2`):** `tribulation_bosses.json` (`61/61` missing), `tribulation_rules.json` (`7/7` missing).
    - **Largest overlay gaps:** `npc_dialogue_lines.json` (`7,085/9,816` = `72.2%`), `events_stories.json` (`6,732/11,592` = `58.1%`), `events_hooks.json` (`2,685/5,807` = `46.2%`), `quest_templates.json` (`1,810/2,459` = `73.6%`), `events_templates.json` (`1,717/1,814` = `94.7%`), `world_place_lore.json` (`1,353/5,977` = `22.6%`), `items_named.json` (`669/1,463` = `45.7%`, incl. `666` Act IX lore + `3` missing Sprint items `hs-blunt-back-iron-blade`, `hs-cracked-sorghum-gourd`, `hs-rain-weathered-bamboo-hat`), `combat_library.json` (`664/1,329` = `50.0%`, all Act IX lore), `world_scripted_events.json` (`444/1,453` = `30.6%`), `cast_life_events.json` (`372/791` = `47.0%`), `items_cong_phap.json` (`271/543` = `49.9%`, all Act IX lore + `2` missing techniques), `items_recipes.json` (`78/103` = `75.7%`), `items_herbs.json` (`73/85` = `85.9%`), `items_treasures.json` (`36/43` = `83.7%`), `crafting_formations.json` (`33/37` = `89.2%`), `combat_effects.json` (`12/12,103`), `world_history.json` (`9/12,363`).
    - **`zh_CN.po`:** `86` missing keys (25 `ui.audio.*`, `ui.fight.*` Duel Scroll / Log, Map UX tooltips, etc.).
- **Root Cause & Fix Sketch:** Expected lag per `.agents/rules/l10n-zh-sync.md` after Acts VII–XI, Sprints 2–5, Audio, Fight VFX, and Map UX—**but** run this sync *after* `NL-01`, `NL-02`, `NL-03`, `NL-05`, and `NL-09` land so `zh_CN` doesn't translate broken VI/EN source strings twice. Execute in 2 `--limit 160` Batch chunks (staying under `3M` tokens each), then run `build_font_subsets.py` -> `Godot --headless --path . --import` -> `font_check.gd` (`G_tofu == 0`, CJK font `<= 4.0 MiB`). **`[API ~$11.19]` · Effort: `S`**
- **Cross-Lane Links:** `@tech-release-auditor` (font subset budget `<= 4.0 MiB` & `G_tofu == 0` post-sync).

---

### NL-05 — Massive English-in-Vietnamese (`vi`) Leak: `5,342` Data Overlay Strings, `642` `vi.po` UI Strings, and `1,813` Đạo Đồ Node Names Remain English or Broken Hybrids in Vietnamese
- **Severity:** `P1`
- **Player Impact:** Vietnamese is the primary cultural home language of *Vạn Đạo Trường Sinh*, yet Vietnamese players constantly hit raw English prose across the world map (province lore), character dossiers (appearances, roles, secrets, desires), item set stories, combat effect tooltips (`"Hiệu ứng chiến đấu: <English>"`), Wiki guides, Đạo Đồ nodes (inconsistent EN-first vs pure-VI Sprint 3 keystones), and `13.1%` of UI strings—including jarring half-translated hybrids like `"Tất cả-In Bid"` and `"Phẩm giai and slots"`.
- **Concrete Evidence:**
  - **Tier-2 `assets/data/l10n/vi/` (`5,342` EN-dominant strings across `14` files):**
    - `world_history.json`: **`3,651`** EN strings — `person.appearance` (`1,386/1,866`), `person.role` (`1,103/1,994`), `person.secret` (`431/509`), `person.wants` (`418/510`), `person.gloss` (`157/1,951`), `person.cause` (`97/147`), `item.story` (`27/34`), `site.note` (`14/14`), `sect.gloss` (`7/50`), `fallen.cause` (`6/11`).
    - `world_provinces.json`: **`692 / 705` (`98.2%`)** `.lore` strings + `12/705` `.gloss`.
    - `combat_effects.json`: **`689`** summaries prepend `"Hiệu ứng chiến đấu: "` onto raw English rules text (e.g., `records."A Bite on the Line".summary`), and `693` names remain raw EN.
    - `items_sets.json`: **`164 / 173` (`94.8%`)** `.story` fields are raw EN.
    - `dao_do_map.json`: **`1,813 / 1,828`** node names (`11/11` starts, `1,759/1,759` notables, `43/58` pre-Sprint-3 keystones) use English-first format (`"Ever-Burning Furnace (Vĩnh Nhiên Lô)"`), clashing directly with Sprint 3's `15` new keystones which use clean Vietnamese (`"Vô Kích Dư Âm"`).
    - `world_continent.json` (`76` glosses), `combat_library.json` (`26` EN-first art names), `ui_terms.json` (`14` fields incl. all `8` `wiki.*` guides + `mua.body`), `dao_do_capabilities.json` (`11/51`), `dao.json` (`11/301` Way summaries e.g. `am_duong`, `can_khon`, `hoa`, `hon`, `thuy`), `items_named.json` (`8`), `items_cong_phap.json` (`7`), `crafting_talismans.json` (`an_than.desc`).
  - **Tier-1 `assets/l10n/ui/vi.po` (`642 / 4,902` = `13.1%`):**
    - `590` identical-to-EN English strings across `char` (`76`), `fight` (`64`), `map` (`62`), `beasts` (`55`), `abode` (`48`), `barter` (`34`), `auction` (`32`), `market` (`32`), `dao_do` (`29`), `succession` (`22`), `inv` (`18`), `sect` (`17`).
    - `52` broken glossary-substituted hybrids: e.g. `ui.auction.all_in_bid_is_only_available_when_your_spend` (`"Tất cả-In Bid is only available..."`), `ui.abode.grade_and_slots` (`"Phẩm giai and slots"`), `ui.barter.tier_1_only_tier_2_needs_warm_10` (`"✓ Bậc-1 only (Bậc-2 needs Warm +10)"`).
- **Root Cause & Fix Sketch:** Base JSON data was authored in English (with Hán-Việt annotations) and copied into `vi/` overlays during M3 scaffolding; later a naive regex gloss-replacer touched `vi.po` and `combat_effects.json`. Build a targeted `backfill_vi_overlays.py` (mirroring `backfill_en_overlays.py`, using `gemini-4-hydrogen` Batch) to cleanly translate the `5,342` VI overlay strings + `642` `vi.po` keys + strip English prefixes from `dao_do_map.json` VI node names, then add a bidirectional EN-in-VI/VI-in-EN check to `lint_strings.py`. **`[API ~$3.50]` · Effort: `M`**
- **Cross-Lane Links:** `@ui-visual-auditor` (Vietnamese UI consistency across Rosewood windows & Astrolabe).

---

### NL-06 — Living-World Surfacing Bottleneck: `NewsWindow` Caps at 50 Unpaginated Rows, Zero HUD Unread Cue, Broken GP Jump Links, and `542/551` Named NPCs Blocked from `world_flag_lines` on `news`
- **Severity:** `P1`
- **Player Impact:** The studio invested heavily in `242` Scripted World Events, `154` CastLife scenarios, and `310` reactive `world_flag_lines`, yet a player playing a 100-year life barely feels this living world:
  1. Over 100 years, `400–600+` newsworthy world/cast/sect events fire, but `NewsWindow` caps display at the latest `50` with no pagination or category tabs—older continental history vanishes from the feed.
  2. There is **no unread badge or subtle toast** when a major continental SWE or CastLife milestone fires, so unless the player manually presses `N`, major world events pass silently (only Great Projects get a HUD banner).
  3. Clicking Great Project news entries no longer gets jump links due to a layout refactor regression.
  4. Asking almost any named character (`542/551` = `98.4%` of voiced Tier-A/B/Kết Đan+ cast) for **"News"** (`news` verb) **never triggers any of the `310` `world_flag_lines`**!
- **Concrete Evidence:**
  - `src/gameplay/session/game_query.gd:5245-5262` (`event_news(s, limit = 50)`) and `src/ui/greybox/map_window_router.gd:258` (`return GameQuery.event_news(session)`): hard 50-item cap, no pagination, no category split (`World Events` / `Cast Life` / `Wars & Sects` / `Acquaintances`), no clickable person/place links on news cards (`src/ui/windows/news_window.gd:314-391`).
  - `src/ui/greybox/map_screen.gd`: `0` hits for `scripted_event_id`, `cast_life`, `unread`, or `news_badge`.
  - **Live regression bug:** `src/ui/greybox/map_screen.gd:10926-10930` (`_attach_news_gp_links`) fetches `var col: VBoxContainer = card.get_child(0) as VBoxContainer`, whereas `src/ui/windows/news_window.gd:340-342` changed `card.get_child(0)` to `outer: HBoxContainer` (`col` is now `outer.get_child(1)`), causing `col == null` and silently skipping every Great Project jump link!
  - **Reactive dialogue suppression:** `src/gameplay/interaction/dialogue_voice.gd:378`:
    ```gdscript
    elif verb_id == "news" and not has_person_lines:
        try_world = not _has_sub(subs, "rumour")
    ```
    In `assets/data/npc_dialogue_lines.json`, **`542 / 551` (`98.4%`)** of voiced cast entries define `person_lines[cast_key].news`, while **`310 / 310`** `world_flag_lines` target `news`. Thus `has_person_lines` is `true` for 98.4% of major cast on `news`, unconditionally suppressing `world_flag_lines`!
- **Root Cause & Fix Sketch:**
  1. Raise `event_news` cap to `250` (or add `Load older` pagination), add filter chips (`World Chronicle`, `Cast Life`, `Wars & Sects`, `Acquaintances`), add clickable person/place jump chips on news cards, and add a lightweight unread dot + optional 4s headline banner for Tier-1 continental SWEs.
  2. Fix `map_screen.gd:10929` by locating the named content column instead of `card.get_child(0) as VBoxContainer`.
  3. In `dialogue_voice.gd:378`, replace `and not has_person_lines` with the same 50/50 deterministic `allow_reactive` coin flip already used for `greet` at lines 365–373 (or prioritize unseen `world_flag_lines` when a world flag fired within the last 8 seasons). **[`$0 in-repo` · Effort: `M`]**
- **Cross-Lane Links:** `@ui-visual-auditor` (`NewsWindow` card layout & unread badge), `@loop-feel-auditor` (world-alive pacing & discovery).

---

### NL-07 — In-Game Wiki Bypasses Tier-2 `ui_terms` Overlays (Stuck in English for VI/`zh_CN`) and Lacks Guides for `8` Major Shipped Systems
- **Severity:** `P1`
- **Player Impact:** Vietnamese and Chinese players opening the in-game Wiki (`Guides` and most `Terms`) read raw English articles even when translations exist in `assets/data/l10n/{vi,zh_CN}/ui_terms.json`. Even in English, players searching the Wiki for **Heavenly Tribulation (2 steps / 15 bosses)**, **Talismans**, **Spirit Beasts & Spirit Insects**, **Artifact Refining**, **Combat Stances (`Composed`/`Pressing`) & Wards**, **Great Projects**, **Mercy / Ties**, or **Succession / Karma / Codex** find no guide articles.
- **Concrete Evidence:**
  - `src/ui/windows/wiki_data.gd:189-228`:
    - For `"term"` entries (L195–200), it checks `glossary.json:wiki_summary_<locale>` / `wiki_body_<locale>` (present for only `12/82` terms in `en`/`vi` and **`0/82` in `zh_CN`**), then falls straight back to base English `assets/data/ui_terms.json`—**never calling `l.resolve_data("ui_terms", ...)`**.
    - For `"wiki"` guide entries (L211–228), it reads raw English `w_entry.get("title")`, `summary`, and `body` from base `assets/data/ui_terms.json`, attaching unused `title_key`/`summary_key` strings that `src/ui/windows/wiki_window.gd:327-356` completely ignores!
  - `assets/data/ui_terms.json` has only **`8`** `wiki.*` guides (`wiki.breakthroughs`, `wiki.cave_abode`, `wiki.combat_formations`, `wiki.dao_do`, `wiki.herbs_alchemy`, `wiki.market_auctions`, `wiki.seasons`, `wiki.tooltips`), and `assets/data/l10n/vi/ui_terms.json` currently stores raw English for all `8`.
- **Root Cause & Fix Sketch:** Wire `l.resolve_data("ui_terms", ...)` into `WikiData._build_view()` for both `"term"` and `"wiki"` entries (and localize `categories()` guide titles), translate the `8` existing guides into VI, and author `8` concise bilingual guides covering the missing systems (Tribulation, Talismans, Beasts/Insects, Refining, Combat Stances/Wards/Pre-Flight, Great Projects, Ties/Mercy, Succession/Karma/Codex). **[`$0 in-repo` · Effort: `M`]**
- **Cross-Lane Links:** `@loop-feel-auditor` (onboarding & system-explanation gaps), `@ui-visual-auditor` (`WikiWindow` article header rendering).

---

### NL-08 — `5.4×` Pulse Weight Skew Buries Act VII's `138` New Pulses, and `239/330` Stories Are Arrival/Region-Bottlenecked With No Discovery Signposts
- **Severity:** `P1`
- **Player Impact:**
  1. During a 100-year life, players repeatedly draw the same `32` legacy pulses (nearly half of all draws) while seeing only a thin slice of Act VII's `138` freshly authored seasonal/cultivation/combat pulses.
  2. Of `330` authored stories, `239` (`72.4%`) only start on `on_arrive` (where they also compete with `273` `on_arrive` hooks under `stories_active_max_player = 3` and `player_events_per_season_max = 2`), `211` (`63.9%`) require specific `region_id` (skewed from `51` stories in Region 14 down to `7–8` in Regions 2/17), `89` require `on_talk` with a specific named NPC, and `219` require specific cast `person_alive` with `16–32` season timeouts. A player who cultivates in one sect/region without blind map-hopping misses `>80%` of the game's best multi-stage sagas.
- **Concrete Evidence:**
  - `assets/data/events_templates.json` (`194` templates, `sum_w = 827`):
    - **Legacy (`32` templates):** `sum_w = 370` (`44.7%`), `avg_w = 11.56`, `max = 50` (`co_duyen_ngo_dao=50`, `co_duyen_di_dan=45`, `co_duyen_linh_duoc=40`, `co_duyen_chi_diem=15`, `linh_thao_hoang_da=12`, `tien_kiep_co_nhan=12`, `lao_gia_ban_thao/cuop_tu_chan_duong/yeu_thu=10`).
    - **Act VII (`138` templates `ev_a7p_*`):** `sum_w = 297` (`35.9%`), `avg_w = 2.15` (`min = 2`, `max = 3`) — **`5.4×` lower per-template draw weight** than legacy!
    - **Act VIII (`24` templates `ev_a8p_*`):** `sum_w = 160` (`19.3%`), `avg_w = 6.67`.
  - `assets/data/events_stories.json` (`330` stories, `1,076` events): `start.hook`: `on_arrive` = `239`, `on_talk` = `90`, `event` = `1`. Condition counts: `person_alive` (`219` stories), `region_id` (`211`), `place_owner` (`159`), `realm_min >= 3` (`51` stories), `cast_key` (`89`), `npc_has_scripted_dao` (`69`).
  - `assets/data/events_budgets.json`: `player_events_per_season_max = 2`, `stories_active_max_player = 3`, `default_cooldown_seasons = 8`.
- **Root Cause & Fix Sketch:**
  1. Rebalance `events_templates.json` weights: raise Act VII `ev_a7p_*` from `2–3` to `5–6` and trim non-bottleneck legacy pulses from `10–12` to `6–7`, plus add a mild per-life repeat-weight decay (`0.35×` after firing once) in `EventTemplateSource`.
  2. Add lightweight **"Local Leads" / "Rumoured Trials"** surfacing (e.g., 1–2 eligible regional story hints shown on the Place Details panel or when asking local NPCs for `news`) so players organically discover nearby multi-stage sagas instead of tripping over them blindly on `on_arrive`. **[`$0 in-repo` · Effort: `M`]**
- **Cross-Lane Links:** `@loop-feel-auditor` (mid/late-game exploration pull & pacing), `@systems-balance-auditor` (reward/co_duyen pacing check).

---

### NL-09 — `67` `visible_when_locked` Story Choices Lack Authored Lock Hints, and All `667` Lock Hints Bypass Tier-2 L10n Overlays (`0%` `zh_CN`)
- **Severity:** `P2`
- **Player Impact:** When players encounter a locked special choice (`visible_when_locked: true`—one of the game's best RPG-reactivity moments showing why a Dao Way, sect, or build pays off narratively), `67` story choices lack an authored lock hint, and in `zh_CN` **all `667`** locked choices fall back to Vietnamese because lock hints are never exported to Tier-2 L10n overlays.
- **Concrete Evidence:**
  - `assets/data/events_stories.json`: `586` `visible_when_locked: true` choices, of which `519` have `lock_hint_vi`/`lock_hint_en` and **`67` have neither** (e.g., `st_bnl_2` choice 3 `player_has_way: bang`, `st_ov_tca_2` choice 3 `sect_id: thien_xu`, `st_ov_dtt_2` choice 3 `player_has_way: dan`, `st_ov_txh_2` choice 3 `player_has_way: kim`, `st_ov_ndd_2` choice 3 `sect_at_war or player_has_way: thuy`, `st_tcl_2`, `st_vth_2`, `st_ttc_2`, `st_htd_2`, `st_tla_2`).
  - `assets/data/events_hooks.json` (`54` `visible_when_locked`) and `assets/data/events_templates.json` (`27` `visible_when_locked`) all have `lock_hint_vi`/`lock_hint_en` inline in base JSON.
  - Exact count of `"lock_hint"` inside `assets/data/l10n/{vi,en,zh_CN}/events_{stories,hooks,templates}.json`: **`0` across all 9 files**.
- **Root Cause & Fix Sketch:** Author the `67` missing VI/EN lock hints in `events_stories.json`, mirror `lock_hint` into `assets/data/l10n/{vi,en}/events_{stories,hooks,templates}.json` overlays, and resolve via `Loc.resolve_data()` in `CentreWindow` so `translate_zh_batch.py` covers all `667` in `zh_CN`. **[`$0 in-repo` · Effort: `S`]**
- **Cross-Lane Links:** `@ui-visual-auditor` (`CentreWindow` locked-choice badge rendering).

---

### NL-10 — `58` EN & `23` VI Player-Facing UI Strings Leak Internal Spec Filenames, AC IDs, and Formula Variables
- **Severity:** `P2`
- **Player Impact:** Immersion breaks abruptly in Cave Abode, Barter, Beasts, News, and Quests tooltips when players read developer design-doc filenames (`cave-abode.md`, `canh-gioi.md`), acceptance-criteria IDs (`AC-EV-36`), GDD index numbers (`#30`, `#16`), and raw formula variable names (`B_remaining`, `P_none`, `Formula A`, `Formula G`).
- **Concrete Evidence:**
  - Direct scan of `assets/l10n/ui/en.po` (`58` hits) and `assets/l10n/ui/vi.po` (`23` hits):
    - `ui.abode.from_cave_abode_md`: `"From cave-abode.md {p0}."`
    - `ui.abode.not_in_the_game_yet_a_home_is_left_when_you`: `"Not in the game yet: a home is left when you open, claim or rent another (cave-abode.md rule 10..."`
    - `ui.abode.optimal_staggered_multi_plot_schedule_maximi`: references `canh-gioi.md`
    - `ui.abode.b_remaining_p_none_active_plots`: `"B_remaining = {p0} · P_none = {p1}% · {p2} active plots"`
    - `ui.barter.direct_trade_eligibility_30`: `"Direct Trade Eligibility (#30)"`
    - `ui.barter.n_30_haggle_clamped_0_84_0_792`: `"#30 Haggle (clamped [0.84×..0.792×])"`
    - `ui.barter.formula_g_raw_no_haggle`: `"Formula G raw (no haggle)"`
    - `ui.beasts.ten_thousand_beasts_one_heart_16_1_beast_col`: `"Ten Thousand Beasts, One Heart (#16): +1 beast & colony..."`
    - `ui.news.ghi_nhan_bien_co_cua_nhan_vat_a_quen_biet_su`: `"...sự kiện lớn toàn giới (AC-EV-36)..."`
    - `ui.quests.ngan_sach_bi_khoa_co_inh_ngay_khi_nhan_uy_th`: `"...(Formula A)."`
- **Root Cause & Fix Sketch:** Early greybox tooltips were extracted verbatim into `.po` catalogs during M3 string externalization without an editorial scrub. Rewrite all `58` EN + `23` VI entries into clean player-facing cultivation copy (e.g. `"Expected brews before lifespan"` instead of `B_remaining`, `"Direct Trade Eligibility"` instead of `(#30)`, removing all `.md` / `AC-*` / `Formula *` citations) and add a spec-jargon lint check to `tools/l10n/lint_strings.py`. **[`$0 in-repo` · Effort: `S`]**
- **Cross-Lane Links:** `@ui-visual-auditor` (tooltip clarity in Abode, Barter, Beasts, Quests, News).

---

### NL-11 — `36/36` Named Spirit Beasts Lack L10n Overlays, Codex Secrets/Beasts/Cast Leak Raw IDs & Unlocalized Fields, `30` Token Mismatches Remain, and `Narrator._talk_template` Hardcodes VI + Male Pronoun
- **Severity:** `P2`
- **Player Impact:**
  1. All `36` named Spirit Beasts (`21` original + `15` Sprint 2–3 additions) have evocative English backstories in `world_history.json` that are completely unlocalized (`0/36` in VI/`zh_CN`) and **never shown in the Codex**—which instead displays raw species tokens like `"crane_raptor"`.
  2. Codex `BOOK_SECRETS` shows raw internal slot IDs (`slot_id (kind)`) with empty descriptions for all `80` `tile_secrets`, and `BOOK_CAST` displays unlocalized English `role`/`gloss`.
  3. `30` overlay entries have `{token}` mismatches between VI, EN, and `zh_CN` (causing missing `{other}`/`{adversary}`/`{place}` references or asymmetric substitution).
  4. `Narrator._talk_template()` (still wired at `game_session.gd:7487` for freeform talk / terminal) hardcodes Vietnamese greetings and the male pronoun `"Hắn kể:"` regardless of NPC gender or active locale.
- **Concrete Evidence:**
  - `assets/data/world_history.json:beasts`: `36` beasts (`36/36` EN `backstory`, `35/36` EN `appearance`); `assets/data/l10n/{vi,en,zh_CN}/world_history.json`: **`0/36`** beast overlay keys. *(Positive check: Sprint 2–3's `+65` named items `731/731`, `+30` arts `664/664`, and Act X's herbs `28/28`, pills `34/34`, formations `12/12`, treasures `14/14` all have `100%` VI/EN provenance lore.)*
  - `src/gameplay/meta/codex.gd:350-355` (`BOOK_SECRETS`: `"title": "%s (%s)" % [sid, kind]`, `"desc": ""` for `80` `tile_secrets`), `codex.gd:360` (`BOOK_CAST`: raw `p.get("role", p.get("gloss", ""))`), `codex.gd:391-396` (`BOOK_BEASTS`: `"desc": str(b.get("species", b.get("appearance", "")))`—always picks raw `species` key over `backstory`!).
  - Non-address `{token}` mismatches across Tier-2 overlays (**`30` total**): `20` in `events_stories.json` (e.g., `st_tx_bridge_1.text`, `st_tx_stele_1.text`, `st_bnl_1.choices[0].failure.text`, `st_ov_txh_2`, `st_ov_txh_3a`, `st_ov_cvc_3`), `7` in `events_hooks.json` (`ev_ov_r01/04/05/06/10`, `ev_her_ha_trieu_dao`), `2` in `quest_templates.json` (`qt_a3_11_stolen_manual_recovery.offer_text[0]`, `qt_a3_12_continental_compact_envoy.stages[1].text[0]`), and `1` in `zh_CN/quest_templates.json` (`qt_ordinary_trade_caravan.stages[2].text[0]` drops `{place}`).
  - `src/gameplay/narrative/narrator.gd:140-160`: hardcoded Vietnamese strings + `' Hắn kể: "%s"'`.
- **Root Cause & Fix Sketch:**
  1. Export `beast.<key>` (`name_hv`, `gloss`, `appearance`, `backstory`, `bond`) into `assets/data/l10n/{vi,en}/world_history.json` (and pick up `zh_CN` in `NL-04`).
  2. Update `codex.gd` + `codex_window.gd` to show localized beast `backstory`, localized `person.<key>` role/gloss, and human-readable secret titles/origins for `BOOK_SECRETS`.
  3. Reconcile the `30` non-address `{token}` mismatches and enforce non-address token parity in `lint_strings.py`.
  4. Replace `narrator.gd:140-160` with `DialogueVoice` or locale-aware, gender-neutral templates. **[`$0 in-repo` · Effort: `M`]**
- **Cross-Lane Links:** `@systems-balance-auditor` (`36` Spirit Beasts catalog), `@ui-visual-auditor` (`CodexWindow` scroll rendering).

---

### NL-12 — `189/301` Non-Flagship Dao Ways Share an Identical 4-Choice Zero-Combat Trial Skeleton, Achievements (`40`) Omit Act X/XI & Great Projects, and `14` Short EN Labels Bloat `2.6×–3.9×`
- **Severity:** `P2`
- **Player Impact:**
  1. Discovering any of the `189` non-flagship Ways (out of `301`) delivers evocative unique opening prose (`295/301` unique EN openers), but **every single trial offers the exact same 4-button formula** (stat check 1, stat check 2, inscribe Dao Slip, leave—**zero** combat tests, crafting sacrifices, or build-resonance choices), making Way trials feel mechanically repetitive after the first few.
  2. Completing major late-game content shipped in Acts X–XI & Sprints 2–3 (surviving the 3-wave *Hóa Thần* Heavenly Tribulation, completing a Great Project, forging a Tier-4 Cave Abode array, bonding Sprint 2–3 Spirit Beasts, activating Keystones) triggers **no dedicated Achievement** (`meta_achievements.json` has only `40` pre-Act-X achievements).
  3. `14` short UI labels in `en.po` expand **`2.6×–3.9×`** over `vi.po` due to full parenthetical Hán-Việt glosses (`"Khí Đạo"` -> `"Artifact Refining (Khí Đạo)"`), risking truncation on compact tabs/badges at `1280×720`.
- **Concrete Evidence:**
  - `assets/data/events_hooks.json`: all `301 / 301` `ev_dao_trial_*` hooks have `choice_count == 4` with **`903` `stat` checks + `301` `none` choices and `0` `combat` checks**. `112 / 301` Ways are referenced inside `events_stories.json` (`64` flagship sagas + lineage/cameo mentions), leaving **`189 / 301` (`62.8%`)** represented solely by this single 4-choice stat-check hook.
  - `assets/data/meta_achievements.json` (`40` entries, `100%` clean VI/EN/`zh_CN` parity): only `1` generic tribulation achievement (`do_kiep_thanh_cong`), `0` Great Project achievements, `0` Heavenly Treasure / Abode Formation achievements, `0` Spirit Beast roster / Keystone buildcraft achievements.
  - `assets/l10n/ui/en.po` vs `vi.po` short-label expansion outliers (`14` keys `>= 2.6×`): `ui.char.craft.khi_dao` (`3.9×`: `"Khí Đạo"` vs `"Artifact Refining (Khí Đạo)"`), `realm.1` (`3.4×`: `"Trúc Cơ"` vs `"Foundation Establishment"`), `ui.dyn.heavenly_tribulation_thien_kiep` (`3.3×`), `ui.dyn.artifact_refining_luyen_bao` (`3.2×`), `term.phap_bao` (`3.1×`).
- **Root Cause & Fix Sketch:**
  1. Upgrade a high-impact batch of `40–60` popular non-flagship `ev_dao_trial_*` hooks to include varied non-stat choices (phantom/beast combat trials, material/pill offerings, `visible_when_locked` root/craft mastery shortcuts).
  2. Add `8–10` bilingual Achievements for Act X (Heavenly Treasures, Abode Formations), Act XI (2-step *Thiên Kiếp* / *Hóa Thần* calamity), Great Projects, and Sprint 2–3 Spirit Beasts / Keystones.
  3. Audit the `14` `>= 2.6×` EN short labels and use `msgctxt "short_label"` (without parenthetical Hán-Việt) on narrow tab/badge slots while keeping full Hán-Việt glosses in headers and tooltips (respecting the `han-viet-terminology.md` ruling). **[`$0 in-repo` · Effort: `M–L`]**
- **Cross-Lane Links:** `@systems-balance-auditor` (non-flagship Dao Way gameplay payoff), `@ui-visual-auditor` (`1280×720` tab/badge truncation on the 14 bloated EN labels).

---

## Recommended Fix Order (Maximum Player-Perceived Polish per Hour)

1. **Immediate `$0` Hotfix Wave (P0s — ~1 day):** `NL-01` (translate `31` legacy pulses + `ev_dao_glimpse_insight` + `25` `en.po` keys) -> `NL-02` (remove `65` `_is_en()` branches + harden `lint_strings.py`) -> `NL-03` (localize Season Summary rumours + wire `world_scripted_events`/`cast_life_events` into `Loc.render_chronicle()`).
2. **Living-World & Reference Wiring Wave (P1/P2 `$0` — ~2 days):** `NL-06` (`NewsWindow` cap/filters/unread/GP jump fix + unblock `542/551` NPCs on `world_flag_lines`), `NL-07` (`WikiData` overlay wiring + 8 missing guides), `NL-08` (pulse weight rebalance + local story leads), `NL-09` (67 lock hints + overlay migration), `NL-10` (scrub 58 EN / 23 VI spec jargon leaks), `NL-11` (36 beasts overlays, Codex polish, 30 token fixes, `Narrator` fix).
3. **One Consolidated Batch Translation Wave (`[API ~$14.70]` total):** Run `NL-05` (`~$3.50` VI backfill for `5,342` data + `642` `.po` EN-in-VI leaks) **first**, then run `NL-04` (`~$11.19` chunked `translate_zh_batch.py --changed-only --limit 160` × 2) + font subset rebuild & `font_check.gd` so all three locales hit true 100% parity in a single pass.
4. **Content Craft Wave (`$0`, optional post-RC):** `NL-12` (diversify non-flagship Dao Way trial choices, add 8–10 Act X/XI/GP achievements, tighten 14 compact EN short labels).

---

## Cross-Lane Corroborations from Peer Audits

- **`@ui-visual-auditor` (`#10` — `UV-03`, `UV-10`):** Independently confirmed `centre_window.gd:1032-1036` hardcoded bilingual situation labels (`"Phục kích (ambush)"` in `01_event_card.png`, covered in `NL-02`) and additionally flagged that `DaoDoScreen` search indexes only raw internal stat IDs (`khi_huyet_pct`, `attack_pct`) without localized stat names or locale-switch cache invalidation (`UV-03` — pairs directly with `NL-05` Đạo Đồ VI node-name cleanup).
- **`@loop-feel-auditor` (`#13` — `LF-04`, `LF-09`, `LF-12`):** Flagged three complementary prose/copy issues that fold cleanly into `NL-01`/`NL-10`: stale `"ON · 3-wave Hóa Thần gauntlet"` copy in `game_menu.gd:751` (predates Act XI's 2-step tribulation), raw worldgen/Power Rankings debug stats in the `"A new life"` opening modal (`game_session.gd:413-447`), and unaccessible `search()` clues / hidden secrets (`game_session.gd:2061`, amplifying `NL-11`'s `BOOK_SECRETS` gap) plus missing Spare/Kill consequence chips in `CentreWindow.show_mercy_result()` (right alongside `NL-01`'s untranslated Vietnamese Mercy prompt in `en.po`).
- **`@tech-release-auditor` (`#12` — `TR-09`):** Noted `.github/workflows/tests.yml` omits `run_l10n_ci.py`; hardening `lint_strings.py` (`NL-01`/`NL-02`/`NL-05`/`NL-10`) and wiring it into GitHub Actions will prevent `_is_en()` branches, language leaks, and spec jargon from ever regressing.

