# Clean-Room Audit 04 — Narrative Reachability, Prose Quality, World Reactivity, Codex/Wiki & Trilingual L10n

**Auditor:** `@narrative-l10n-auditor`
**Scope:** Live narrative data (`assets/data/*.json`), trilingual L10n catalogs & Tier-2 overlays (`assets/l10n/ui/{vi,en,zh_CN}.po`, `assets/data/l10n/{vi,en,zh_CN}/`), `Loc` / `LocaleFormat` / `DialogueVoice` / `EventEngine` / `ScriptedWorldEvents` / `CastLifeEngine` / `NewsWindow` / `WikiData` / `Codex` / `CodexWindow`, and bundled fonts.

---

## Executive Diagnosis

The underlying authored writing of *Ten Thousand Daos* (`Vạn Đạo Trường Sinh`) is genuinely strong: sampled Vietnamese and English prose across stories, hooks, quests, scripted world events, place lore (1,494/1,494 places), named item lore, and cast bios reads with concrete sensory imagery, consistent xianxia register, almost zero AI clichés, and 100% VI/EN Tier-1 `.po` and Tier-2 overlay CI coverage. However, **critical runtime wiring and L10n-pipeline defects currently bury or corrupt large swaths of that authored craft**: (1) **four authored event hooks (`on_talk`, `on_season_start`, `on_known_death`, `interaction`) are never raised into `EventEngine`**, rendering **90 multi-stage stories (132 stages — including all 69 NPC Dao-awakening arcs and all 16 Đạo Lữ romance arcs) plus 89 hook templates (221 scenes total)** 100% unreachable in live play; (2) **1,496 Vietnamese item, technique, and combat-art names** in `assets/data/l10n/vi/` leak English-first `"English Name (Hán-Việt)"` strings to Vietnamese players; (3) **living-world visibility breaks at the `NewsWindow` boundary**, where `GreatProjectsSim`, `SectPolitics`, `MapChange`, and `ProvincesEvents` omit `newsworthy: true` (silently dropping completed Great Projects, sect wars/pacts/feuds, and secret-realm openings from the news feed), while ~60+ `log_event()`/`_log_deed()` calls bypass W10 `text_key` and leak raw VI/EN prose across locales; and (4) **Wiki, Codex, and enabled `zh_CN` (Beta)** suffer major localization bypasses/gaps (413 missing `zh_CN.po` keys, 1,951 missing `zh_CN` Tier-2 records, 84% of cast `person_lines` absent from `zh_CN` with no per-entry fallback, and unlocalized Wiki/Codex categories).

---

## Ranked Findings

### NL-01 — 90 Authored Multi-Stage Stories (`on_talk`) & 89 Hook Events Are 100% Unreachable Dead Content (221 Scenes)
- **Proposed Severity:** `P0`
- **Player Impact:** Over a quarter of all authored multi-stage stories (90 / 330 = 27.3%) — including **every single NPC Dao-awakening quest (69)**, **every single Đạo Lữ romance multi-stage arc (16)**, 4 signature cast arcs (`mac_quy_khu`, `so_ngoc_ho`, `manh_da_vu`, `ngu_lam_son`), and chronicle story `story_chronicle_van_hac_03` — plus **89 authored hook events** (all 33 seasonal pulse-hooks, all 13 friend/mentor/companion mourning events on death, 34 `on_talk` scenes, and 9 `interaction` scenes) can **never trigger** in normal gameplay. Players who talk to featured cast, mourn fallen allies, or enter a new season miss 221 fully written scenes.
- **Exact Verified Evidence:**
  - `src/gameplay/interaction/interaction_service.gd:536-541`: `_exec_greet()` triggers `_templates.generate_on_talk(ctx, npc, session.rng)` and **never** calls `session._raise_event_hook("on_talk", ...)` or `event_engine.raise_hook("on_talk", ...)`.
  - `src/gameplay/events/event_template_source.gd:1016-1046`: `eligible_on_talk()` only scans `Array(_gd.event_templates().get("templates", []))` (5 legacy `on_talk` templates in `events_templates.json`), ignoring all **34 `on_talk` templates** in `events_hooks.json` and completely bypassing `EventEngine.raise_hook()`'s story-starter loop (`src/gameplay/events/event_engine.gd:150-188`).
  - `assets/data/events_stories.json` static audit: 330 total stories (`239 on_arrive`, **`90 on_talk`**, `1 event`). Breakdown of the 90 dead `on_talk` stories (**132 stages**): `story_dao_*` (69), `story_dl_*` (16), `story_cast_*` (4), `story_chronicle_van_hac_03` (1).
  - `src/gameplay/session/game_session.gd:1303`: calls `event_engine.on_season_start(...)`, which ticks follow-ups and active stories (`src/gameplay/events/event_engine.gd:212-322`) but **never** calls `raise_hook("on_season_start", ...)`. Zero callers of `_raise_event_hook("on_season_start", ...)` exist anywhere in `src/` -> **33 `on_season_start` templates** in `events_hooks.json` (`ev_trait_choose_heir`, `ev_trait_poison_flare`, `ev_hook_season_start_qi_tide`, `ev_ov_w09`, `ev_ov_r06`, etc.) are unreachable.
  - Zero references to `"on_known_death"` exist anywhere in `src/` -> **13 `on_known_death` templates** in `events_hooks.json` (`ev_hook_known_death_tidings`, `ev_a7h_29` *"Ba Chén Rượu Trắng Tiễn {other}"*, `ev_a7h_30` *"Di Vật Của {other} Được Chuyển Tới"*, etc.) are unreachable.
  - **9 `interaction` hook templates** in `events_hooks.json` (`ev_ov_r02`, `ev_ov_r08`, `ev_ov_r11`, `ev_mid_04/06/10/12/16/18`) have zero callers in `src/` and are absent from `assets/data/npc_interactions.json:interaction_events`.
- **Concrete Fix Proposal:**
  1. In `interaction_service.gd:_exec_greet()`, route `on_talk` through `session._raise_event_hook("on_talk", {"other_id": npc_id, "npc_id": npc_id})` (keeping legacy `eligible_on_talk` templates eligible by having `event_template_source.gd:hook_templates("on_talk")` merge both files, which it already does at line 573!).
  2. In `game_session.gd` season-start flow (near line 1303 / 1394), invoke `_raise_event_hook("on_season_start", {"year": year, "season": season, "queue_only": true})`.
  3. In the NPC death handler (when a met NPC / tied NPC / cast member dies during `WorldTicker` or combat), enqueue `_raise_event_hook("on_known_death", {"other_id": dead_id, "npc_id": dead_id, "queue_only": true})`.
  4. Either re-tag the 9 `events_hooks.json` `interaction` templates to `on_talk` or add a lightweight `interaction` hook dispatch after non-greet social verbs (`gift`/`work`/`help`/`spar`).
  5. Add a static CI check in `event_data_validator.gd` / `tools/` asserting every `hook` in `events_hooks.json` and `events_stories.json` has a registered emitter.
- **Effort:** `M` (2–3 hours + unit/integration tests for all 4 hooks)
- **Cost:** `$0 in-repo`

---

### NL-02 — 1,496 Vietnamese Named Item, Technique & Combat-Art Names Leak English-First `"English (Hán-Việt)"` Strings in `vi`
- **Proposed Severity:** `P1`
- **Player Impact:** In Vietnamese (`vi`) — the game's original cultural home locale — **~90% of all combat arts, cultivation techniques, and named artifacts** display English titles first with Vietnamese relegated to parentheses (e.g., `"Seal of the Turning Season (Chuyển Quý Ấn)"`, `"Fan of the Evening Market (Vãn Thị Phiến)"`, `"Afterimage Sword Canon (Tàn Ảnh Kiếm Kinh)"`). This breaks immersion on every inventory tooltip, fight log, sect library row, and market listing, and violates standing terminology policy (`han-viet-terminology.md`, `llm-parked.md`).
- **Exact Verified Evidence:**
  - Python scan across all 43 `assets/data/l10n/vi/*.json` overlay files matching `^([A-Z][A-Za-z0-9'\-\s,]+?)\s*\(([^)]+)\)$` where left side has zero Vietnamese diacritics and right side contains Vietnamese diacritics:
    - `assets/data/l10n/vi/combat_library.json`: **627 / 668** art names (93.9%), e.g. `a-branch-in-spring` -> `"A Branch in Spring (Xuân Phát Chi)"`, `the-ninth-verse` -> `"The Ninth Verse (Đệ Cửu Khúc)"`, `rime-lotus` -> `"Rime Lotus (Sương Liên)"`.
    - `assets/data/l10n/vi/items_named.json`: **623 / 731** item names (85.2%), e.g. `ld-nine-bend-toll-seal` -> `"Toll Seal of the Nine Bends (Cửu Khúc Quan Ấn)"`, `lh-evening-market-fan` -> `"Fan of the Evening Market (Vãn Thị Phiến)"`, `td-listening-robe` -> `"Robe of the Listening Dawn (Thính Hiểu Bào)"`.
    - `assets/data/l10n/vi/items_cong_phap.json`: **246 / 273** technique names (90.1%), e.g. `afterimage-sword-canon` -> `"Afterimage Sword Canon (Tàn Ảnh Kiếm Kinh)"`, `appraisers-eye` -> `"Appraiser's Eye (Giám Bảo Nhãn)"`.
    - **Total:** **1,496** English-first names in `vi` overlays (copied verbatim from base JSONs, which use English+Hán-Việt design-doc notation).
- **Concrete Fix Proposal:**
  1. Run a deterministic Python normalizer over `assets/data/l10n/vi/{combat_library,items_named,items_cong_phap}.json` extracting the Hán-Việt parenthetical title as the canonical Vietnamese `name` (e.g., `"Xuân Phát Chi"`, `"Vãn Thị Phiến"`, `"Tàn Ảnh Kiếm Kinh"`), with manual spot-review of the remaining ~10% records that lack parentheses.
  2. Add a lint rule to `tools/l10n/lint_strings.py` forbidding English-first `"ASCII (VI)"` `name`/`title` patterns in `assets/data/l10n/vi/`.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### NL-03 — Living-World News Blind Spots: Great Project Completions, Sect Wars/Pacts/Feuds & Secret-Realm Openings Silently Dropped From `NewsWindow`
- **Proposed Severity:** `P1`
- **Player Impact:** Major continental milestones that should make the world feel alive — Great Projects completing across sects, dynamic sect wars/pacts/feuds/new sect foundings, cycling secret realms opening, territory transfers, and regional disasters — **never appear in `NewsWindow` (`Tin Giang Hồ`)** unless the player happens to be a patron or personally met a listed person. In particular, the `Sects` news tab misses all procedural `SectPolitics` diplomacy and war transitions.
- **Exact Verified Evidence:**
  - `src/gameplay/events/event_engine.gd:666-683`: `EventEngine.is_news_for_player()` admits an event **only** if `bool(data.get("newsworthy", false))` is true OR an ID in `event_rec["people"]` matches a met person in `db.table("people")`. Neither `event_engine.gd` nor `game_query.gd` checks `data.get("news")`.
  - `src/gameplay/world/great_projects_sim.gd:1935, 2038-2047`: sets `"news": is_news` instead of `"newsworthy": is_news`. When a sect finishes a Great Project (`great_project_completed`), `people` is `[]` (line 1996–2007 only adds player owner/patron), so `is_news_for_player()` returns `false` and the completion never reaches `NewsWindow`! Additionally, line 1991 hardcodes `proj_name = str(kd.get("name_en", kind))` into `text_params["project_name"]`, leaking English project names into VI and `zh_CN`.
  - `src/gameplay/sects/sect_politics.gd` (18 `db.log_event()` calls, e.g. lines 864, 1121 `sect_pact`, 1133 `sect_feud`): **0 occurrences of `"newsworthy"`**. Its `people` array passes `[sect_id_a, sect_id_b]`, which do not exist in `db.table("people")`, so `is_news_for_player()` drops every dynamic sect pact, feud, war, and new sect founding from `NewsWindow`.
  - `src/gameplay/world/map_change.gd:125, 153, 216` (`realm_opened`, `territory_change`, `scar`) and `src/gameplay/world/provinces_events.gd:310` (province disasters/booms): **0 occurrences of `"newsworthy"`** and empty `people` arrays -> all dropped from `NewsWindow`.
  - By contrast, `ScriptedWorldEvents` (`scripted_world_events.gd:1300`) and `CastLifeEngine` (`cast_life_engine.gd:1496`) **do** correctly set `"newsworthy": true` — so those two pipelines work cleanly.
- **Concrete Fix Proposal:**
  1. In `great_projects_sim.gd:2039`, set `"newsworthy": is_news` alongside `"news": is_news`, and pass `kind` (or resolve localized project name in `Loc._enrich_chronicle_params`) instead of hardcoded `name_en`.
  2. Set `"newsworthy": true` on major public `db.log_event()` calls in `sect_politics.gd` (wars, truces, pacts, feuds, sect founding/fall), `map_change.gd` (`realm_opened`, `territory_change`, `scar`), and major `provinces_events.gd` disasters/booms.
  3. Add unit tests verifying `GameQuery.event_news()` surfaces completed Great Projects, dynamic sect wars/pacts, and secret-realm openings.
- **Effort:** `S`
- **Cost:** `$0 in-repo`

---

### NL-04 — Mixed-Language Chronicle & News Leakage (~60+ Gameplay `log_event()` Calls Bypass W10 `text_key`)
- **Proposed Severity:** `P1`
- **Player Impact:** Even when gameplay events appear in `NewsWindow` (Personal/Sects/Cast tabs), NPC rumour sharing, or `Codex -> Lives` (`chronicle_summary`), **~60+ dynamic gameplay log calls** bake hardcoded Vietnamese or English sentences directly into `WorldDB.events` without W10 `(text_key, text_params)`. English and Chinese players read raw Vietnamese in personal deeds, sect events, and story summaries, while Vietnamese players read raw English for Dao capstones and story timeouts — and raw snake_case slugs (`dao_lu`, `timed_out`, `region_id`) leak straight into player prose.
- **Exact Verified Evidence:**
  - `src/gameplay/interaction/interaction_service.gd` (**22 `_log_deed()` calls**, lines 519–1758): hardcoded Vietnamese (`"%s gặp gỡ %s tại %s."`, `"%s tặng %s cho %s."`, `"%s uy hiếp %s đoạt %d linh thạch."`, etc.). Line 1433 even interpolates raw `bond_kind` snake_case: `"%s kết %s với %s." % [player.name, bond_kind, str(npc.name)]`.
  - `src/gameplay/sects/sect_politics.gd` (**18 calls**, e.g. lines 864, 1121, 1133), `src/gameplay/world/map_change.gd` (**3 calls**, lines 125, 153, 216 — also interpolating raw `cause` slug), `src/gameplay/world/discovery.gd` (**2 calls**, lines 266, 280), `src/gameplay/sects/sect_works.gd:863`, `src/gameplay/quests/quest_service.gd:2389`, `src/gameplay/world/provinces_events.gd:310`: all hardcoded Vietnamese, zero `text_key`.
  - `src/gameplay/events/event_engine.gd:437, 599` and `game_session.gd:7772`: hardcode Vietnamese (`"thành công"` / `"thất bại"`, and `"Câu chuyện '%s' kết thúc (%s)."` with raw English `status` slug such as `timed_out` or `failed`), while `event_engine.gd:230, 271, 286, 295` emit hardcoded English (`"Follow-up '%s' expired..."`, `"Story '%s' timed out."`).
  - `src/gameplay/dao/dao_way.gd:2280, 2617` (`"%s comprehended %s in %s."`, `"%s comprehends %s."`) and `src/gameplay/session/game_session.gd:5540` (`"%s resonated with a Dao Comprehension Slip."`): hardcoded English, while `game_session.gd:2458, 2547` hardcode Vietnamese (`"%s mở động phủ tại %s."` — line 2458 also prints raw `rec.region_id` instead of the region's display name!).
- **Concrete Fix Proposal:**
  1. Migrate all ~60 remaining dynamic `log_event()` / `_log_deed()` sites to attach W10 `{"text_key": "history.<kind>", "text_params": {...}}` (resolving `bond_kind`, `cause`, `status`, and `region_id` through `Loc` rather than raw IDs).
  2. Add the corresponding `history.*` templates to `en.po`, `vi.po`, and `zh_CN.po` (or `world_generation.json` overlays), keeping `event_rec["text"]` as a clean fallback for legacy pre-#34 saves.
  3. Add a CI grep/AST check flagging any new `log_event()` without `text_key` / `scripted_event_id` / `cast_life`.
- **Effort:** `M`
- **Cost:** `$0 in-repo`

---

### NL-05 — Enabled `zh_CN` (Beta) Has Severe, Ungated L10n Gaps Across UI, Events, Quests, Dialogue & Tribulations
- **Proposed Severity:** `P1`
- **Player Impact:** `zh_CN` (`简体中文 (Beta)`) is exposed directly to players in `l10n_config.json:enabled_locales`, yet playing in `zh_CN` rapidly devolves into a jarring English/Chinese patchwork: **84% of random pulse events, 70% of quests, 56% of multi-stage stories, 100% of Heavenly Tribulation bosses/rules, all 667 locked-choice hints, all 11 supplemental Wiki guides/terms, and 413 UI strings** fall back to English. Worse, **`npc_dialogue_lines.json` lacks per-entry fallback**, so **461 of 551 cast characters silently lose their unique voice** in `zh_CN`, and **~60–67% of reactive world-flag lines, bond lines, and regional rumours simply vanish**.
- **Exact Verified Evidence:**
  - `tools/l10n/run_l10n_ci.py --skip-godot` gates **only** `vi` and `en` (`C_ui(vi/en)=1.0000/1.0000`) and omits `zh_CN` entirely.
  - `assets/l10n/ui/zh_CN.po`: **4,816 / 5,229 keys** — **413 missing UI keys** (314 directly referenced in `src/`: `ui.menu` 53, `ui.trib` 52, `ui.abode` 39, `ui.succession` 32, `ui.quests` 27, `ui.centre` 26, `ui.audio` 25, `ui.fight` 22, `ui.news` 20, `ui.codex` 20, `ui.dao_do` 19, `ui.sort` 15, etc.).
  - `assets/data/l10n/zh_CN/`: **1,951 missing Tier-2 records** across 16 domains (19,798 / 21,749 = 91.0% total, but severely depleted in narrative/quest/endgame files):
    - Missing entire files (0%): `tribulation_bosses.json` (0/15), `tribulation_rules.json` (0/2).
    - Major gaps: `events_templates.json` (**32/200 = 16.0%**), `items_treasures.json` (3/14 = 21.4%), `crafting_formations.json` (3/12 = 25.0%), `quest_templates.json` (**66/217 = 30.4%**), `items_recipes.json` (12/34 = 35.3%), `items_herbs.json` (11/28 = 39.3%), `events_stories.json` (**619/1,406 = 44.0%**), `cast_life_events.json` (**207/393 = 52.7%**), `events_hooks.json` (**573/845 = 67.8%**), `world_scripted_events.json` (**504/726 = 69.4%**), `ui_terms.json` (122/141 = 86.5%; missing all 11 supplemental guides/terms), `meta_achievements.json` (52/60 = 86.7%; missing 8 recent achievements), `world_history.json` (3,111/3,158 = 98.5%).
  - `assets/data/l10n/zh_CN/npc_dialogue_lines.json` vs `en`/`vi`: generic lines **290 / 924 (31.4%)**, cast `person_lines` **90 / 551 characters (16.3%; 427 / 2,270 lines)**, `world_flag_lines` **136 / 310 (43.9%)**, `bond_lines` **66 / 200 (33.0%)**, `regional_rumours` **80 / 240 (33.3%)**. Because `Loc.load_overlay_document("npc_dialogue_lines")` (`src/ui/l10n/loc.gd:405-410`) returns the `zh_CN` file wholesale when non-empty, `DialogueVoice` never sees the missing 461 cast members or 468 reactive/rumour entries.
  - **4 dropped `{other}` tokens** in `assets/data/l10n/zh_CN/events_stories.json` (`st_tx_bridge_1.text`, `st_tx_stele_1.text`, `st_a5_05_c.log`, `st_a5_06_b2.log`), and **0 / 667 `lock_hint`** translations across `zh_CN/events_*.json`.
  - `src/ui/windows/news_window.gd:686-766` (`_season_icon_id`, `_news_category_icon_id`, `_decorate_news_line`) and `src/gameplay/session/game_query.gd:5942-5959` (`_classify_news_category`) only match EN/VI keywords — zero Chinese keywords, degrading news categorization and icon decoration in `zh_CN`.
- **Concrete Fix Proposal:**
  1. Complete `zh_CN` translation batches using the existing `tools/l10n/translate_zh_batch.py` pipeline for the 413 `.po` keys, 1,951 Tier-2 records, `npc_dialogue_lines.json` gaps, and 667 `lock_hint`s; fix the 4 dropped `{other}` tokens.
  2. Re-run the CJK font subsetter (`assets/fonts/cjk/noto_serif_cjk_subset.otf`) after translating so every newly introduced Hanzi has a glyph (currently 0 missing out of 4,728 existing glyphs).
  3. Add per-entry fallback merge in `Loc.load_overlay_document("npc_dialogue_lines")` (or `DialogueVoice`) so partial locales never silently erase cast voices or reactive rumours; add Chinese keyword sets to `news_window.gd` and `game_query.gd`; add a non-blocking or Beta-floor `zh_CN` telemetry gate to `run_l10n_ci.py`.
- **Effort:** `L` (translation batching + code fallback + font re-subset)
- **Cost:** `[API ~$8–15]` for bulk `zh_CN` translation + `$0 in-repo` for code/CI/font subsetting

---

### NL-06 — Wiki (`wiki_data.gd`) & Codex (`codex.gd` / `codex_window.gd`) Bypass Tier-2 L10n Overlays, Leak Hardcoded English & WIP Dev Copy, and Contain a Broken `[[dao_nguyen]]` Link
- **Proposed Severity:** `P1`
- **Player Impact:** Players opening the two primary in-game reference encyclopedias (`F1` Wiki and `X` Codex) in Vietnamese or Chinese hit walls of untranslated English across Traits, Items, Realms, Elements, Formations, Ties, Codex Book Effects, and 7 of 10 Codex knowledge books. Additionally, special formation pages display WIP dev copy (`"Not obtainable yet..."`), and clicking `[[dao_nguyen]]` inside the very first glossary entry (`terms[0]`) opens an "unknown entry" dead page.
- **Exact Verified Evidence:**
  - `src/ui/windows/wiki_data.gd`:
    - **Traits (151 entries, lines 515–524, 768–800):** reads raw `t.name`, `t.name_vi`, `t.meaning`, `tier_names`, `world_price` directly from `traits.json` — ignores `assets/data/l10n/{vi,en,zh_CN}/traits.json`!
    - **Items (6 groups, lines 401–442, 558–572):** reads raw `t.name` and `t.desc` from base JSONs — only `lore` calls `l.resolve_optional_data(...)`.
    - **Realms (5 entries, line 378)** & **Elements (18 entries, lines 396, 543):** read raw `r.desc` and `e.role_desc` — ignore `cultivation_realms.json` and `character_elements.json` overlays.
    - **Formations (50 diagrams, lines 579–588, 694, 748–750):** read raw `d.name`, `d.idea`, and call `Diagrams.rule_words()` (`src/gameplay/crafting/diagrams.gd:941-966`), which is hardcoded English (`"damage"`, `"art speed"`, `"health lost"`, `"seconds since you were hit"`). Line 733 also renders WIP dev copy: `"Not obtainable yet: it comes with a special place or person."`
    - **Ties (lines 444–465, 548–557):** read raw bilingual strings from `ui_windows.json`.
  - `assets/data/glossary.json` (`terms[0].wiki_body_en` and `wiki_body_vi`): contains broken link **`[[dao_nguyen]]`** — `dao_nguyen` does not exist in `ui_terms.json` or `WikiData.SUPPLEMENTAL_TERMS`.
  - `assets/data/meta_codex.json`: **no Tier-2 overlay exists** (`assets/data/l10n/{vi,en,zh_CN}/meta_codex.json` all absent). All 10 book `effect` lines (`"Known recipes appear in the craft list from day one..."`, `"Profile (name, sect, known traits)..."`) display in hardcoded English across all locales (`src/ui/windows/codex_window.gd:326-328, 432-440`).
  - `src/gameplay/meta/codex.gd:312-569` + `src/ui/windows/codex_window.gd:355-378`: `codex.gd` builds `recipes`, `variants`, `secrets`, `cast`, `techniques`, `items`, `herbs`, and beast families/insects directly from base JSONs and hardcoded English builders (`_secret_kind_label`, `_secret_fallback_desc`, `"Spirit Beast lineage (%s affinity%s)."`, `"Talisman Treasure (Phù Bảo) sealing pattern for Tier %d."`). `codex_window.gd` only resolves Tier-2 overlays for `BOOK_HISTORY` and `BOOK_BEASTS` (and optional `lore`).
- **Concrete Fix Proposal:**
  1. Wire `l.resolve_data(...)` in `wiki_data.gd` for Traits, Items (`name`/`desc`), Realms (`desc`), Elements (`role_desc`), Formations (`name`/`idea`), and localized `Diagrams.rule_words(loc)` (via `.po` keys); replace WIP `"Not obtainable yet..."` at `wiki_data.gd:733` with diegetic lore (`"Obtained only through a fated site or person."` / localized key).
  2. Add `dao_nguyen` to `ui_terms.json` (and `l10n/{vi,en,zh_CN}/ui_terms.json`) or retarget the `glossary.json:terms[0]` link to `[[dao_do]]`.
  3. Add `assets/data/l10n/{vi,en,zh_CN}/meta_codex.json` (or `.po` keys `ui.codex.book.<id>.effect`) and route `codex_window.gd` entry titles/descriptions through `Loc.resolve_data()` for all 9 knowledge books, replacing hardcoded English builders in `codex.gd:507-569` with `.po` templates.
- **Effort:** `M`
- **Cost:** `$0 in-repo`

---

### NL-07 — 123 Conditional Branches Across 68 `world_scripted_events.json` Events Require Never-Set `ov_*` World Flags
- **Proposed Severity:** `P2`
- **Player Impact:** **28.1% of all Scripted World Events (68 / 242)** include authored player-intervention branches (e.g., mediating or raiding a desert toll, brokering a star-ore assay pact, stabilizing a cinnabar vein) whose `requires_flags` are **never set anywhere in the game**. Because every event includes an unconditional fallback branch (`no_fallback = 0`), none of them break or crash — but all 123 alternate world outcomes and their localized chronicle texts are completely unreachable, making those 68 world events rail-locked to their default outcome.
- **Exact Verified Evidence:**
  - Python cross-check of all `requires_flags` in `assets/data/world_scripted_events.json` (242 events, 726 branches, 484 conditional branches) against every other JSON file in `assets/data/*.json`, every `set_world_flags` inside `world_scripted_events.json` itself, and every `.gd` file in `src/`:
    - **123 conditional branches across 68 events** require flags absent from the entire codebase/data:
      - `ov_geo_*`: 44 branches
      - `ov_cr_*`: 38 branches (e.g., `swe_cr_1208_da_quang_desert_toll` requiring `ov_cr_desert_toll_truce` / `ov_cr_desert_toll_raid`; `swe_cr_1211_chan_kim_thoi_tinh_ore` requiring `ov_cr_star_ore_pact` / `ov_cr_star_ore_seize`; `swe_cr_1214_le_hoa_tam_kiem_pass` requiring `ov_cr_north_pass_pact` / `ov_cr_north_pass_duel`)
      - `ov_a5_*`: 33 branches
      - `ov_phen_*`: 8 branches
  - By contrast, `npc_dialogue_lines.json` `world_flag_lines` (310/310) and `regional_rumours` (240/240) have **0** unreferenced flags — all cleanly matched to live flags!
- **Concrete Fix Proposal:**
  1. Audit the 68 affected `world_scripted_events.json` entries: where a matching player story/hook already sets a similar flag under a different name, align the flag ID (`$0 in-repo`).
  2. For the remaining unbuilt intervention arcs, either author concise prelude hook events/stories setting those `ov_*` flags (`[API ~$3–6]`) or rebind selected branches to existing live world/sect/story flags (`$0 in-repo`) so the continent visibly branches on player actions.
  3. Add a static flag-referential-integrity check to CI so `world_scripted_events.json` can never drift from flag setters again.
- **Effort:** `M` (rebind/cleanup) to `L` (author missing prelude hooks)
- **Cost:** `$0 in-repo` (rebind/align) or `[API ~$3–6]` (author new prelude hooks)

---

### NL-08 — Internal Spec IDs, Dev Jargon & Raw Snake_Case Leak Into Live `.po` Catalogs + Missing `ui.talisman.sealing_exhaustion*` Key
- **Proposed Severity:** `P2`
- **Player Impact:** Players encounter internal development milestone tags (`W6`, `W2`, `Bước 13b`, `步骤 13b`, `AC-TG-26`, `AC-EV-36`, `AC-WG-56`), raw snake_case code variables (`pb_ready_cd`, `pb_windup`, `qi_cost`, `p_keep`, `companion_health_pct`, `linh_thach_khoang`, `maintain_feed`, `c_swarm_base`, `payload_scale`, `cap17_natal_bonus`, `q_extras_ceiling_pp`), and CLI flags (`buildgen`, `--set`) directly inside live tooltips, combat readouts, and beast/inventory hints. Additionally, a missing `.po` key for talisman sealing exhaustion can emit a `[MISSING:...]` sentinel in breakdown tooltips.
- **Exact Verified Evidence:**
  - `assets/l10n/ui/en.po` (8 verified hits):
    - `odds.w6.caution_ambush` / `odds.w6.caution_foreseen`: `"Caution (W6): Enemy carries concealed talismans or a Phù Bảo..."`
    - `ui.abode.seed_purchases_blocked_w2_rarity_market_gate`: `"seed purchases blocked (W2 rarity/market gate)"`
    - `ui.beasts.companion_vitality_endurance_companion_healt`: `"Companion Vitality / Endurance (companion_health_pct)"`
    - `ui.fight.interrupted_on_stun_down_costs_are_unrefunde`: `"...and pb_ready_cd resets."`
    - `ui.mat_pick.excludes_linh_thach_khoang_bound_reserved_pl`: `"Excludes linh_thach_khoang, bound, reserved..."`
    - `ui.achievements.reason.cheated`: `"Debug commands, buildgen, or --set overrides were used..."`
    - `ui.map.a_rival_foundation_disciple_blocks_the_mount`: contains `(W6)` in demo/tooltip prose.
  - `assets/l10n/ui/vi.po` (5 verified hits): `W2` in `ui.abode.seed_purchases_blocked_w2_rarity_market_gate`, `Bước 13b` in `ui.beasts.step_13b_order_*` / `ui.beasts.step_13b_payment_order_*` / `ui.mat_pick.on_failure_*`, and `W6` in `ui.map.a_rival_foundation_disciple_blocks_the_mount`.
  - `assets/l10n/ui/zh_CN.po` (14 verified hits): `AC-TG-26` (`ui.inv.ac_tg_26_resale_preview_charges_capped_offer`), `AC-EV-36` & `AC-WG-56` (`ui.news.ghi_nhan_bien_co_cua_nhan_vat_a_quen_biet_su`), `cap17_natal_bonus` / `c_swarm_base` / `payload_scale` (`ui.beasts.beast_soul_union_*`), `maintain_feed` / `步骤 13b`, `pb_windup` / `qi_cost` / `pb_ready_cd` / `p_keep`, `npc_relationships.json`, `q_extras_ceiling_pp`, `companion_health_pct`.
  - `src/ui/l10n/locale_format.gd:393-401`: queries `ui.talisman.sealing_exhaustion_step` with fallback `ui.talisman.sealing_exhaustion` — **neither key exists** in `en.po`, `vi.po`, or `zh_CN.po`.
- **Concrete Fix Proposal:**
  1. Scrub all 27 verified spec/code-jargon strings across `en.po`, `vi.po`, and `zh_CN.po` into clean diegetic phrasing (e.g., `"pb_ready_cd"` -> `"readiness cooldown"`, `"linh_thach_khoang"` -> `"spirit stone ore"`, `"Bước 13b"` -> `"thứ tự khấu trừ mỗi mùa"`, strip `(W6)` / `(W2)` / `(AC-*)`).
  2. Add `ui.talisman.sealing_exhaustion_step` and `ui.talisman.sealing_exhaustion` to all three `.po` catalogs.
  3. Add a regex denylist (`W\d+`, `AC-[A-Z]+-\d+`, `Bước 13b`, `步骤 13b`, snake_case outside `{tokens}`) to `tools/l10n/lint_strings.py`.
- **Effort:** `XS` (30–60 minutes)
- **Cost:** `$0 in-repo`

---

### NL-09 — Late-Realm & Off-Screen NPC Pulse Pool Thinning + Legacy `Narrator._talk_template` Hardcoded Vietnamese
- **Proposed Severity:** `P3`
- **Player Impact:** Across a 100-year playthrough (400 seasons), random season pulses skew heavily toward early-realm scenarios (136 templates at Luyện Khí + 41 at Trúc Cơ, versus only **+15 new at Kết Đan**, **+19 at Nguyên Anh**, and **+21 at Hóa Thần**), while early-realm pulses stay eligible forever on an 8–12 season cooldown and dilute high-realm fantasy. Separately, only **6 of 232 pulse templates** are marked `npc_capable`, so off-screen seasonal events across 5,000 NPCs repeatedly recycle the same 6 templates. Finally, `Narrator._talk_template()` (`src/gameplay/narrative/narrator.gd:151-172`, still wired via `game_session.gd:7689`) hardcodes Vietnamese greeting/rumour templates if ever called in non-VI locales.
- **Exact Verified Evidence:**
  - `assets/data/events_templates.json` + `events_hooks.json` pulse audit (232 pulse templates total):
    - Newly unlocked by realm: Realm 0 = 136, Realm 1 = 41, Realm 2 (Kết Đan) = 15, Realm 3 (Nguyên Anh) = 19, Realm 4 (Hóa Thần) = 21.
    - `npc_capable == true`: **6 / 232** (2.6%).
    - Minor opening repetition in `events_hooks.json`: `"Sau trận giao đấu"` (15× in `on_fight_end`), `"As tribulation clouds part"` (10× in `on_tribulation_end`).
  - `src/gameplay/narrative/narrator.gd:151-172`: hardcodes `'%s mỉm cười: "Đạo hữu lại tới, mời ngồi."'` and `'%s kể: "%s"'`, bypassing `Loc`/`DialogueVoice`.
- **Concrete Fix Proposal:**
  1. Add mild realm-relevance weighting in `EventConditions.effective_weight()` (or `weight_mods`) so high-realm players preferentially roll realm-appropriate pulses (`realm_min >= player.realm_index - 1`) instead of repeating Luyện Khí market encounters at Hóa Thần, and flag ~25–30 more neutral pulse templates as `npc_capable: true`.
  2. Route `Narrator._talk_template()` through `DialogueVoice.pick_line()` (or `Loc`) so free-talk fallback respects active locale.
  3. Optionally expand Kết Đan+ pulse variety by ~20–30 authored events and vary the repetitive `on_fight_end` / `on_tribulation_end` opening clauses.
- **Effort:** `S` (weighting + `narrator.gd` fix) to `M` (new late-realm pulses)
- **Cost:** `$0 in-repo` (weighting + `npc_capable` tagging + `narrator.gd`) or `[API ~$3–5]` (new late-realm pulses)

---

## Verified Strong Areas

To avoid redundant follow-up work in Wave 2, the following areas were audited fresh and verified healthy:

1. **VI/EN Tier-1 & Tier-2 CI Parity:** `python -I tools/l10n/run_l10n_ci.py --skip-godot` passes cleanly with `C_ui(vi/en)=1.0000/1.0000` (5,229 `.po` keys in both `en.po` and `vi.po`, 0 empty, 0 token mismatches across all 3 `.po` files, 0 key collisions, `world_history_bare_hv=0/1011`, `data_bin_l10n_bytes=0`).
2. **Literary Prose Craft (EN & VI):** Sampled prose across `events_templates`, `events_hooks`, `events_stories`, `quest_templates`, `world_scripted_events`, `cast_life_events`, `items_named` lore, `world_place_lore`, `world_history` cast bios, and `npc_dialogue_lines` shows high literary polish: vivid concrete details, matched length parity (EN vs VI averages within ~1–5%), 0 duplicate pulse titles, 0 stub texts (<60 chars), and virtually zero AI clichés (`tapestry`: 1, `testament to`: 0, `delve`: 3 across 3,228 narrative records).
3. **Complete Place Lore Coverage:** `world_place_lore.json` covers **1,494 / 1,494** continent places with 0 missing entries and 0 short/stub entries across all three locales (`vi`, `en`, `zh_CN`).
4. **Dialogue Register & Relational/Vocative System (`DialogueVoice`):** Clean 12-row precedence address table across relational (`vi`, `zh_CN`) and vocative-separated (`en`) modes, deterministic NFC-keyed selection with 0 `session.rng` draws, Vietnamese diacritic-aware sentence capitalization, and **100% valid flag references** on all 310 `world_flag_lines` and 240 `regional_rumours` (0 broken `story_id`s, 0 unset flags).
5. **Visible-When-Locked Hints (VI & EN):** All **667 / 667** `visible_when_locked` choices carry paired `lock_hint_vi` and `lock_hint_en` hints rendered cleanly in `CentreWindow` (`centre_window.gd:747-753`).
6. **CJK Subset Font Coverage:** `assets/fonts/cjk/noto_serif_cjk_subset.otf` (4,728 codepoints in `cmap`, 3.37 MB within 4 MB budget) covers **100%** of all existing CJK characters across `zh_CN.po` (1,411 unique), `assets/data/l10n/zh_CN/*.json` (4,691 unique), and `en.po`/`vi.po` Hán tự — **0 missing glyphs** on current `HEAD`.
7. **Scripted World Events & Cast Life Engine News Architecture:** Both `ScriptedWorldEvents` and `CastLifeEngine` properly set `newsworthy: true`, preserve deterministic save/load behavior, enforce the player-courting romance guardrail (`CastLifeEngine.is_player_courting`), and integrate cleanly with `Loc.render_chronicle()`.
8. **Wiki Controls & Shortcuts Reference:** `wiki_data.gd:36-42` accurately matches live map/window hotkeys (`C/I/R/S/V/J/K/N/P/D/A/X/F1/F/B/E/O`, `+/- /0`, `Enter`, `Space`, `F5/F9`, `Ctrl+S/L/F`, `Esc`) and is localized cleanly in both `vi` and `en`.
