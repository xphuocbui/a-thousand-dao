# H01 Adversarial Audit — `sim-data` 88-JSON Completeness, Field Usage & Bypass Scan

- **Auditor:** Review sub-agent (read-only regression hunter H01)
- **Date:** 2026-12-24
- **Scope:**
  - `v2/crates/sim-data/src/**` & `v2/crates/sim-data/tests/**`
  - All 88 top-level JSON files in `assets/data/*.json`
  - Live readers & hardcoded/bypass tables across `v2/crates/{sim-rules,sim-combat,sim-world,sim-story,sim-session}/src/**`
  - Read-only cross-checks against v1 oracle `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\`
- **Method:** Static source reading + automated Python schema/type/key diff against all 88 live JSONs + strict field-reader scan + `include_str!`/`OnceLock`/`const` table scan. No source/test/doc files edited.
- **Note on excluded stems:** `3` of `88` stems are explicitly skipped at `v2/crates/sim-data/src/registry.rs:455` (`services_llm`, `events_prompts`, `combat_rating_workers`). Verified `0` `get_file(...)` calls in `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\`. The remaining `85` stems are ingested by `GameData::ingest_stem`.

---

## Executive Summary

| Severity | Count | Headline Impact |
|---|---:|---|
| **P0** | 6 | Silent type-mismatch/wrong-key ingestion bugs actively zeroing live gameplay/UI systems (`items_sets`, `combat_library.bases.common_ward`, `combat_effects.host_dao`, `traits.gained.opposed`, `world_history.{events,people}.{tier,famous}`, `npc_interactions.verbs.sub_b_v`) |
| **P1** | 14 | Silent drops/mismatches on ingested JSON fields (incl. `world_continent` massive drop + reversed `feature_bits`, `quest_templates.stages.text` 853/853, `npc_emergent_arcs.variants.fallback` 32/32, `cultivation_realms` 8 fields + broken `ladder.rs` lookup, `vfx_recipes` prefix mismatch in `fight.rs`, `events_templates`/`events_hooks`, `npc_dialogue_lines.exclude_cast_keys`, `dao_do_capabilities`, `items_cong_phap`, `items_herbs`, `meta_achievements`, `great_projects`, `glossary`), plus `1` remaining `include_str!` (`portraits.json`) and `7` `sim-world` `OnceLock` fallback duplicates + hardcoded `const` tables |
| **P2** | 6 | Metadata/precision/doc-comment drift, `L10nOverlay` raw `serde_json::Value`, `items_named` #298 `npc: false`, `f64 -> f32` narrowing, `unwrap_or_else` serde-error swallowing, blind spots in `full_85_stems_parity.rs` |
| **Dead `GameData` fields** | 14 (+1 cache-only) | `14` of `96` `pub` fields on `GameData` have `0` live readers across the 5 sim crates (`1` of them, `vfx_archetypes`, is read in `v2/edge/sim-cli/src/main.rs`). A 15th (`quest_rules`) is only `.clone()`d into `CachedStoryData` and never read. |

---

## P0 Findings (Silent Data Destruction / Live Gameplay & UI Bugs)

### P0-1: `items_sets.json` — `bonuses[].mods` reads wrong JSON key (`"mods"` vs `"modifiers"`), wiping ALL 173 set bonuses in `sim-rules` and `InventoryView`
- **Where (ingest):** `v2/crates/sim-data/src/ingest_domain.rs:41` (`parse_scoped_mods(b.get("mods"))`), struct `ItemSetBonusDef` at `v2/crates/sim-data/src/defs_domain.rs:12`.
- **JSON truth:** In `assets/data/items_sets.json`, `173` bonus entries use `"modifiers"`, `0` use `"mods"`. Also `sets[].story` (`173/173` sets) is completely dropped (`defs_domain.rs:23`, `ingest_domain.rs:49`).
- **Live blast radius:**
  - `v2/crates/sim-rules/src/items/sets.rs:89` loops `for m in &bonus.mods` -> **0 modifiers emitted for all 173 sets** on the character sheet.
  - `v2/crates/sim-session/src/views/character.rs:497-500` loops `bonus.mods` -> **every `InventoryView.set_bonuses[].summary` is empty**.
  - Note: `v2/crates/sim-combat/src/compiler/library_tables.rs:94-101` accidentally masked this in combat by checking `b.fields.get("modifiers")` before falling back to `b.mods`.
- **Fix:** Change `ingest_domain.rs:41` to `parse_scoped_mods(b.get("modifiers"))` (and verify `ScopedModDef` reads `"key"` — `parse_scoped_mods` already handles `.get("stat").or_else(|| .get("key"))`). Add `pub story: String` to `ItemSetDef` (`defs_domain.rs:23`) and populate `story: opt_str(s, "story")` in `ingest_domain.rs:49`. Add a parity assertion requiring `bonus.mods.len() > 0` for `items_sets` in `full_85_stems_parity.rs`.

### P0-2: `combat_library.json` — `bases[].common_ward` parsed as `String` instead of object; ALL 4 base common wards dropped
- **Where (ingest):** `v2/crates/sim-data/src/ingest_combat.rs:179` (`common_ward: opt_string(v, "common_ward")`), struct `CombatBaseDef` at `v2/crates/sim-data/src/defs_combat.rs:410`.
- **JSON truth:** All `4/4` non-null `common_ward` values (out of `32` bases) are JSON objects `{id, name, fields, not_run}`, never strings:
  - `chuong`: `Golden Bell (Kim Chung Tráo)` (`per_hit`)
  - `dao_bao`: `Qi-Scattering Robe (Tán Khí Bào)` (`drain`)
  - `giap`: `Black Tortoise Shell (Huyền Quy Giáp)` (`cast`)
  - `thuan`: `Golden Light Shield (Kim Quang Thuẫn)` (`cast`)
- **Live blast radius:** `v2/crates/sim-session/src/views/fight_compile.rs:499-502` checks `bdef.common_ward.as_deref()` -> **always `None`**, so base-gear common wards are never granted during fight compilation.
- **v1 oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\build\build_generator.gd:834,2762,5736` and `build_generator_fast.gd:1123` read `common_ward` as a dict.
- **Fix:** Change `CombatBaseDef.common_ward` to `Option<CombatWardDef>` (or keep `common_ward_id: Option<String>` alongside `common_ward: Option<CombatWardDef>`). In `ingest_combat.rs:179`, parse object via the existing ward helper (note: handle `fields` as optional because `combat_library.items.wards` has 2 entries with `fields: null`: `soul-song-seal-clear-mind-ward`, `soul-song-seal-hushed-vigil-ward`). Update `fight_compile.rs:499` to use the ward's `id`/definition.

### P0-3: `combat_effects.json` — `host_dao` parsed as `String` instead of `Vec<String>`; ALL 5,468 / 6,051 effects lose `host_dao`
- **Where (ingest):** `v2/crates/sim-data/src/ingest_combat.rs:47` (`host_dao: opt_string(v, "host_dao")`), struct `CombatEffectDef` at `v2/crates/sim-data/src/defs_combat.rs:178`.
- **JSON truth:** `5,468` of `6,051` effects (`90.4%`) have `"host_dao": ["<dao_id>", ...]` (`list`, `0` strings). Because `CombatEffectDef` has no `extra` map, `host_dao` is **irrecoverably dropped to `None` for all 5,468 effects**.
- **v1 oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\dao\dao_way.gd:1041,4148` stores and consumes `host_dao` as an array.
- **Fix:** Change `CombatEffectDef.host_dao` to `Vec<String>` and parse with `opt_str_vec(v, "host_dao")` (also tolerate single string via `opt_str_or_vec` if needed). Add an assertion in `full_85_stems_parity.rs` confirming `>= 5,468` effects have non-empty `host_dao`.

### P0-4: `traits.json` — `gained[].opposed` parsed as `Vec<String>` instead of `String`; ALL 16 gained-trait mutual exclusions disabled
- **Where (ingest):** `v2/crates/sim-data/src/ingest_meta.rs:53` (`let opposed = opt_str_vec(t, "opposed");`), struct `TraitDef` at `v2/crates/sim-data/src/defs.rs:481`.
- **JSON truth:** `16/16` `"opposed"` entries in `traits.json` (all in `gained`) are JSON **strings** (e.g. `"battle_hardened"` -> `"shaken"`, `"shaken"` -> `"battle_hardened"`, `"scarred"` -> `""`), `0` are arrays.
- **Live blast radius:** `v2/crates/sim-rules/src/character/traits.rs:221` iterates `for opp in &t.opposed` -> **always empty**, so gained-trait exclusions never fire in `effects_from_game_data` / `are_compatible_gd`. (`v2/crates/sim-session/src/ticker/gd_bridge.rs:292` only checks `traits_meta.opposed_v2`, not `t.opposed`.)
- **Fix:** In `ingest_meta.rs:53`, parse `"opposed"` accepting both `Value::String(s)` (ignoring empty `""`) and `Value::Array(...)` into `Vec<String>` (reusing `opt_str_or_vec` moved to `ingest_util.rs`). Add a parity test asserting `gained:battle_hardened` has `opposed == ["shaken"]`.

### P0-5: `world_history.json` — `events[].tier` (1,011/1,011), `events[].famous` (4/4), and `people[].tier` (1,994/1,994) irrecoverably destroyed by wrong types AND omitted from `extra`
- **Where (ingest):**
  - `v2/crates/sim-data/src/ingest_world.rs:250` (`tier: opt_u32(p, "tier")`; `"tier"` is inside `P_OMIT` at line `198`). Struct: `HistoryPersonDef` (`defs_world.rs:127`).
  - `v2/crates/sim-data/src/ingest_world.rs:327` (`tier: opt_u32(e, "tier")`; `"tier"` is inside `E_OMIT` at line `319`). Struct: `HistoryEventDef` (`defs_world.rs:178`).
  - `v2/crates/sim-data/src/ingest_world.rs:335` (`famous: opt_bool(e, "famous")`; `"famous"` is inside `E_OMIT` at line `319`).
- **JSON truth:**
  - `events[].tier`: `1,011/1,011` are strings in `["annal", "hidden", "landmark"]` (`0` ints) -> always `0`.
  - `events[].famous`: `4/4` are strings (`C001: "Phù Tang Cảnh"`, `C011: "Đào Nguyên Cảnh"`, `A212: "Cố Lũy"`, `C019: "Thiết Mã Cảnh"`) (`0` bools) -> always `false`.
  - `people[].tier`: `1,994/1,994` are strings `{"A": 209, "B": 405, "C": 1380}` (`0` ints) -> always `0`.
- **Live blast radius:** `v2/crates/sim-session/src/worldgen_history.rs:710` computes `news: Some(he.tier >= 2 || he.famous)` -> **always `false` for 100% of all 1,011 authored historical events**, and persists corrupted `"tier": 0, "famous": false` into `EventRecord.data` at line `715`.
- **Fix:** Change `HistoryPersonDef.tier: String`, `HistoryEventDef.tier: String` (with `opt_str`), and `HistoryEventDef.famous: String` (or `Option<String>`). Update `worldgen_history.rs:710` to check `he.tier == "landmark" || !he.famous.is_empty()` and store the real strings in `EventRecord.data`.

### P0-6: `npc_interactions.json` — `verbs[].sub_b_v` parsed as `f64` instead of dict; live acceptance formula drops `-20 / -5 / -15` modifiers
- **Where (ingest):** `v2/crates/sim-data/src/ingest_social.rs:140` (`sub_b_v: opt_f64(v, "sub_b_v")`), struct `InteractionVerbDef` at `v2/crates/sim-data/src/defs_social.rs:101`.
- **JSON truth:** `1/1` verb defining `sub_b_v` stores a dict: `{"loan": -20, "guide": -5, "introduction": -15}`.
- **Live blast radius:** `v2/crates/sim-story/src/interaction/verbs.rs:142` computes `(cur_att as f64) + vdef.b_v + vdef.sub_b_v`, silently adding `0.0` instead of the sub-verb penalty (`-20`, `-5`, `-15`).
- **v1 oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\interaction\interaction_rules.gd:198` reads `sub_b_v` as a `Dictionary`.
- **Fix:** Change `InteractionVerbDef.sub_b_v` to `OrdMap<String, f64>` parsed via `parse_f64_map_clean(v.get("sub_b_v"))`. Update `verbs.rs:142` to look up the active sub-action key (e.g. `req.sub_action`).

---

## P1 Findings (Silent Drops, Mismatches, Broken Lookups & Bypasses)

### P1-1: `quest_templates.json` — `stages[].text` parsed as `String` instead of `Vec<String>`; ALL 853/853 stage texts lost
- **Where:** `v2/crates/sim-data/src/ingest_social.rs:51` (`text: opt_str(st, "text")`), `"text"` is inside `STAGE_OMIT` (`ingest_social.rs:25`), struct `QuestStageDef` (`defs_social.rs:11`).
- **JSON truth:** `853/853` quest stages across all `225` templates store `"text"` as `list[str]`. Currently `""` on every stage and excluded from `extra`.
- **Fix:** Change `QuestStageDef.text` to `Vec<String>` parsed via `opt_str_vec(st, "text")` (or accept both string and array).

### P1-2: `npc_emergent_arcs.json` — `variants[].fallback` parsed as `bool` instead of dict; ALL 32/32 variant fallbacks lost
- **Where:** `v2/crates/sim-data/src/ingest_social.rs:313` (`fallback: opt_bool(v, "fallback")`), struct `ArcVariantDef` (`defs_social.rs:266`).
- **JSON truth:** `32/32` variants store `"fallback"` as a dict (e.g. `{"actor_died": {"headline_key": ...}, ...}`). `ArcVariantDef` has no `extra` map, so all 32 fallback definitions are destroyed.
- **Fix:** Change `ArcVariantDef.fallback` to `OrdMap<String, DataVal>` parsed via `opt_dataval_map(v, "fallback")`.

### P1-3: `world_continent.json` — Reversed `legend.feature_bits` (0/11 loaded) + massive silent drop of top-level and nested sections
- **Where:** `v2/crates/sim-data/src/registry_ingest.rs:14-146`, structs `WorldMapMetaDef` (`defs_domain.rs:262`), `RegionDef` (`defs.rs:324`), `PlaceDef` (`defs.rs:343`).
- **JSON truth vs ingested:**
  - `legend.feature_bits`: JSON is `{"lava": 1, "hot_spring": 2, ..., "miasma_source": 1024}` (`String -> u32`), but `registry_ingest.rs:47-50` parses `(k.parse::<u32>(), v.as_str())` -> **`0/11` entries loaded**.
  - **Dropped top-level keys:** `minor_sects` (`43`), `routes` (`670`: 394 track, 192 road, 48 trunk, 36 lane), `arrays` (`7`), `origins` (`3`), `origin_homes` (`3`), `grid_file`, `qi_file`, `source`.
  - **Dropped `great_sects[]` fields (`11/12`):** only `.key` kept (`registry_ingest.rs:55-64`). Drops `name`, `name_han`, `gloss`, `tier`, `leans`, `regions`, `seat_region`, `seat`, `seat_array`, `seat_array_density`, `seat_moved`.
  - **Dropped `regions[]` fields (`5/12`):** `biomes`, `centre_tile`, `mean_rain_mm`, `mean_temp_c`, `neighbours`.
  - **Dropped `places[]` fields (`20/40`):** `black_market` (`3` black markets), `black_market_gloss`, `black_market_lore`, `black_market_name`, `black_market_name_han`, `black_market_patron`, `former`, `founded`, `key` (`50`), `lived`, `name_han`, `no_site`, `note`, `province` (`1,240`), `qi` (`1,494`), `resource` (`40`), `seat_moved`, `site_grade`, `site_kind`, `v2_slot`.
- **v1 oracle:** Verified read in `continent_data.gd:64` (`minor_sects`), `continent_data.gd:86` (`arrays`), `game_query.gd:1197,1339` (`feature_bits`), `game_query.gd:1943` (`routes`), `game_query.gd:282,1835` (`black_market`).
- **Fix:** Flip `WorldMapMetaDef.feature_bits` to `OrdMap<String, u32>` using `parse_u32_map(legend.get("feature_bits"))`. Add typed structs/fields for `minor_sects`, `great_sects`, `routes`, `arrays`, `origins`, `origin_homes`, `grid_file`, `qi_file`, plus `extra: OrdMap<String, DataVal>` (or explicit typed fields for `black_market*`, `qi`, `resource`, `site_kind`, `site_grade`, `province`, `key`, `name_han`) on `RegionDef` and `PlaceDef`.

### P1-4: `cultivation_realms.json` — `realms[]` drops 8 tuning fields + `ladder.rs` reads nonexistent `"raw_realms_meta"` key
- **Where (ingest):** `v2/crates/sim-data/src/registry_ingest.rs:166-199`, struct `RealmDef` (`defs.rs:462`).
- **Dropped fields (5/5 realms):** `bottleneck_bar`, `climb_growth`, `climb_total`, `entry_requirement`, `khi_huyet_mult`, `linh_luc_base`, `stage_curve_groups`, `than_thuc_mult`.
- **Live consumer broken:** `v2/crates/sim-rules/src/cultivation/ladder.rs:146-156` checks `gd.cultivation_realms_meta.sections.get("raw_realms_meta").and_then(|s| s.get("bottleneck_bars"))` — **key does not exist in `cultivation_realms.json`**, so `bar_cost`, `realm_climb_total` (`ladder.rs:248`), and `realm_climb_growth` (`ladder.rs:259`) **always ignore `GameData`** and return hardcoded `DEFAULT_BAR_COSTS`, `DEFAULT_CLIMB_TOTALS`, and `DEFAULT_CLIMB_GROWTH`.
- **v1 oracle:** `src/gameplay/cultivation/ladder.gd:86,101`, `cast_life_engine.gd:759`, `scripted_world_events.gd:796-797`.
- **Fix:** Add the 8 fields to `RealmDef` and populate them in `ingest_realms`. Update `ladder.rs` (`bar_cost`, `realm_climb_total`, `realm_climb_growth`) to read directly from `gd.realms`, using defaults only when `gd.realms.is_empty()`.

### P1-5: `vfx_recipes.json` — Bucket-prefixed intern keys break lookup in `fight.rs:150`, and most recipe fields are dropped
- **Where:** `v2/crates/sim-data/src/registry_ingest.rs:202-235` interns under `format!("{bucket}:{k}")` (e.g. `"arts:<id>"`), dropping every field except `archetype`, `element`, `duration_ms`, and `beat_count` (dropping `beats` payloads, `accent_hue_shift`, `cast_role`, `domain_mask`, `group`, `hit_stop_ms`, `icon_*`, `linger_*`, `ribbon`, `scale`, `shake_px`, `signature`, `tier`, `color`, `rotation_deg_per_sec`, `shatter_archetype`, `style`, `texture_path`, `mandala`, etc.).
- **Live consumer broken:** `v2/crates/sim-session/src/views/fight.rs:150` calls `gd.vfx_recipes.get_by_key(&row.name)`. Verified `0` occurrences of `"arts:"`/`"wards:"`/`"talismans:"`/`"tribulation_bosses:"` prefixes in `v2/crates/sim-combat/src/**` (`init_log.rs:265` stores raw `name`). So `vfx_recipe_key` is **always `None`**.
- **Fix:** Either add a bucket-aware lookup helper on `GameData` (or resolve `format!("{bucket}:{}", row.name)` in `fight.rs:150` based on `row.kind`), and retain `fields: OrdMap<String, DataVal>` on `VfxRecipeDef` (`defs.rs:518`) so beat payloads and visual params aren't discarded.

### P1-6: `events_templates.json` & `events_hooks.json` — `text` list variants (`4/224`) and outcome `{build_piece, empty_text}` (`36` / `4`) silently dropped
- **Where:** `v2/crates/sim-data/src/ingest_story.rs:466` (`text: opt_str(value, "text")`) and `ingest_story.rs:507-512` (`parse_outcome`). Structs: `EventTemplateDef` (`defs_story.rs:78`), `EventOutcomeDef` (`defs_story.rs:24`).
- **JSON truth:**
  - `4/224` `events_templates` entries (`co_duyen_chi_diem`, `co_duyen_linh_duoc`, `co_duyen_di_dan`, `co_duyen_ngo_dao`) store `"text"` as `list[str]` (len `3`) -> parsed as `""`.
  - Outcome `"build_piece"` (`dict`): `14` in `events_hooks.json`, `22` in `events_templates.json` -> dropped.
  - Outcome `"empty_text"` (`str`): `4` in `events_templates.json` -> dropped.
- **v1 oracle:** `event_engine.gd:2133`, `event_resolver.gd:869,875`.
- **Fix:** Add `text_variants: Vec<String>` (or store primary + variants) in `EventTemplateDef` and add `build_piece: Option<DataVal>` + `empty_text: String` to `EventOutcomeDef`.

### P1-7: `npc_dialogue_lines.json` — `world_flag_lines[].exclude_cast_keys` dropped on `202/346` entries
- **Where:** `v2/crates/sim-data/src/ingest_social.rs:178-189`, struct `WorldFlagLineDef` (`defs_social.rs:169`).
- **JSON truth:** `202` of `346` `world_flag_lines` have `exclude_cast_keys: Vec<String>`.
- **v1 oracle:** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\gameplay\interaction\dialogue_voice.gd:1034-1043` and `interaction_validator.gd:412`.
- **Fix:** Add `pub exclude_cast_keys: Vec<String>` to `WorldFlagLineDef` and parse via `opt_str_vec(w, "exclude_cast_keys")`; honor it in `sim-story/src/interaction/dialogue_voice.rs`.

### P1-8: `dao_do_capabilities.json` — `incompatible` and `mutually_exclusive_with` dropped
- **Where:** `v2/crates/sim-data/src/ingest_meta.rs:368-379`, struct `DaoDoCapabilityDef` (`defs_meta.rs:163`).
- **JSON truth:** Capabilities `16` and `17` specify `incompatible` and `mutually_exclusive_with` (cross-referencing `[17]` and `[16]`).
- **v1 oracle:** `dao_do_tree.gd:1986`, `beast_keeper.gd:2077-2092`, `build_generator.gd:1573`.
- **Fix:** Add `pub incompatible: Vec<u32>` and `pub mutually_exclusive_with: Vec<u32>` to `DaoDoCapabilityDef` and parse with `opt_u32_vec`.

### P1-9: `items_cong_phap.json` — `templates[]` drops 7 fields (`passives` 257, `source` 256, `lore` 64, `signature_sect` 50, `effects` 35, `fallen_ruin` 11, `fallen_sect` 11)
- **Where:** `v2/crates/sim-data/src/ingest_items.rs:106-130`, struct `CongPhapTemplateDef` (`defs_items.rs:84`). No `extra` map.
- **Fix:** Add typed fields (`passives: Vec<DataVal>`, `effects: Vec<DataVal>`, `source: String`, `lore: String`, `signature_sect: String`, `fallen_sect: String`, `fallen_ruin: Option<u32>`) or an `extra: OrdMap<String, DataVal>` populated via `strip_doc_omit_map`.

### P1-10: `items_herbs.json` — `herbs[].elements` (`23/28` herbs) dropped
- **Where:** `v2/crates/sim-data/src/ingest_items.rs:154-179`, struct `HerbDef` (`defs_items.rs:128`).
- **Fix:** Add `pub elements: Vec<String>` and populate with `opt_str_vec(h, "elements")`.

### P1-11: `meta_achievements.json` — `one_life` (`4`) and `requires_tribulation` (`4`) dropped
- **Where:** `v2/crates/sim-data/src/ingest_meta.rs:407-415`, struct `AchievementDef` (`defs_meta.rs:191`).
- **Fix:** Add `pub one_life: bool` and `pub requires_tribulation: bool` and parse with `opt_bool`.

### P1-12: `great_projects.json` — `kinds[].name` and `kinds[].desc` (`10/10` each) stripped in `K_OMIT` without being stored
- **Where:** `v2/crates/sim-data/src/ingest_meta.rs:519-534`, struct `GreatProjectKindDef` (`defs_world.rs:538`).
- **Detail:** `K_OMIT` includes `"name"` and `"desc"`, yet `GreatProjectKindDef` only stores `name_en`, `name_vi`, `desc_en`, `desc_vi`.
- **Fix:** Either add `pub name: String` / `pub desc: String` to `GreatProjectKindDef` or remove `"name"` and `"desc"` from `K_OMIT`.

### P1-13: `glossary.json` — Drops 3 top-level sections + `9/16` fields on all 84 terms
- **Where:** `v2/crates/sim-data/src/ingest_domain.rs:308-330`, struct `GlossaryTermDef` (`defs_domain.rs:283`).
- **Dropped:** Top-level `tiers` (`6`), `collision_rules` (`10`), `exemptions` (`5`). Per-term (`84/84`): `en_prose_case`, `forbidden_aliases`, `han_tu`, `wiki_body_en`, `wiki_body_vi`, `wiki_enabled`, `wiki_summary_en`, `wiki_summary_vi`, `zh_tw`.
- **Fix:** Retain `GlossaryMetaDef` (`tiers`, `collision_rules`, `exemptions`) if needed by l10n/wiki, and add the 9 term fields (or `extra: OrdMap<String, DataVal>`) to `GlossaryTermDef`.

### P1-14: Remaining `include_str!` bypass + `OnceLock` duplicate fallback tables + hardcoded `const` tables
- **Direct `include_str!` bypass (outside `assets/data/`):**
  - `v2/crates/sim-session/src/views/mod.rs:20,53`: `const PORTRAITS_JSON: &str = include_str!("../../../../../assets/portraits/portraits.json");` parsed via `serde_json::from_str` into a `static OnceLock<PortraitCatalog>`. (Wait: no `include_str!` remains for any of the 88 `assets/data/*.json` files in `src/`; test fixtures in `sim-combat`/`sim-core` are test-only.)
  - Fix: Load `portraits.json` via `AssetSource` (or document as deliberate non-`assets/data/` UI bundle).
- **`OnceLock` caches + hardcoded fallback duplicates in `sim-world/src/`** (all use one-shot `OnceLock::set`, which prevents reloading an overridden `AssetSource` in the same process, and swallow serde failures via `unwrap_or_else(|_| fallback_...)`):
  - `v2/crates/sim-world/src/economy/mod.rs:272-273,337` (`ECONOMY_CFG_CACHE`, `CRAFT_FUEL_CACHE`, `fallback_economy_config()`; also note `EconomyConfig` ignores `black_markets`, `goods`, `grand_auctions`, `shelf`, plus extra keys inside `auction`: `auction_period_years`, `grand_venue_specialty_bias`, `house_category_weights`).
  - `v2/crates/sim-world/src/provinces/buildings.rs:51,99` (`BUILDING_CFG_CACHE`, `default_building_config()`).
  - `v2/crates/sim-world/src/provinces/cave_abode.rs:53-54,118,125` (`CAVE_ABODE_CFG_CACHE`, `MAP_WORKS_SUBSET_CACHE`, `default_cave_abode_config()`).
  - `v2/crates/sim-world/src/provinces/great_projects.rs:45,97` (`GP_CFG_CACHE`, `default_great_project_config()`; only pulls `3` of `32` constants: `scar_c`, `base_max_grade`, `sect_alloc_cap_frac`).
  - `v2/crates/sim-world/src/provinces/map_production.rs:43,108` (`MAP_PROD_CFG_CACHE`, `default_map_production_config()`).
  - `v2/crates/sim-world/src/provinces/mod.rs:51,123` (`ITEM_RARITY_CACHE`, `default_item_rarity_config()`).
  - `v2/crates/sim-world/src/provinces/provinces_season.rs:79,167` (`PROVINCE_CFG_CACHE`, `default_province_config()`).
  - *(Verified `AuctionCfg.k_bidders` has `#[serde(rename = "K_bidders")]` and `economy.json` matches all required `EconomyConfig` fields; `CaveAbodeConfig` and `MapProductionConfig` also match their top-level keys.)*
- **Hardcoded `const` tables duplicating/bypassing `GameData`:**
  - `v2/crates/sim-rules/src/cultivation/ladder.rs:9-20` (`DEFAULT_BANDS`, `DEFAULT_CLIMB_TOTALS`, `DEFAULT_CLIMB_GROWTH`, `DEFAULT_BAR_COSTS`, `DEFAULT_GREAT_BONUS`, `DEFAULT_SMALL_BONUS` — directly tied to P1-4).
  - `v2/crates/sim-world/src/demographics/s2_people.rs:22-32` (`REPL_SURNAMES`, `REPL_GIVEN_A`, `REPL_GIVEN_B` — `12` each instead of `gd.world_names` which has `120` surnames / `150` given names!).
  - `v2/crates/sim-story/src/evergreen/mod.rs:56` (`CYCLE_SCHEDULES` — duplicates `world_generation.json["evergreen_cycles"]`).
  - `v2/crates/sim-story/src/agency/arcs.rs:24` (`ARC_FAMILIES` — duplicates `gd.npc_emergent_arcs.families`).
  - `v2/crates/sim-story/src/agency/dynamic_ages.rs:17` (`ARCHETYPE_IDS` — duplicates `gd.dynamic_ages.archetypes`).
  - `v2/crates/sim-rules/src/dao/mastery.rs:14` (`VALID_GROUPS` — duplicates `gd.dao_do_masteries.groups` keys) and `DEFAULT_BUDGET_BY_REALM` / `DEFAULT_NPC_BUDGET_BY_REALM`.
  - `v2/crates/sim-rules/src/dao/allocator_tables.rs:193-285` (`KS_NEVER_GREEDY_SET`, `DEFENSIVE_SCOPED_STATS`, `WARD_BONUS_STATS`, `OUT_OF_FIGHT_STATS`) and `v2/crates/sim-rules/src/dao/way_tables.rs:34,64` (`SECT_SIGNATURE_WAYS`, `GENERIC_SECT_SIGNATURE_WAYS`) — ported verbatim from GDScript constants (no JSON source yet, verify intended).
  - `v2/crates/sim-session/src/views/character.rs:22-52` (`FALLBACK_STATS`, `TALENT_ROWS`, `LINH_CAN_ROWS`), `v2/crates/sim-session/src/worldgen.rs:39` (`MARKET_CLASSES`).
- **Fix:** Replace `OnceLock` fallback tables with explicit `GameData`-threaded config structs (or `RwLock<Option<...>>` as `sim-story/src/data_cache.rs:53` already does, failing loud in non-test builds when config deserialization fails), and switch `s2_people.rs` / `evergreen/mod.rs` / `arcs.rs` / `dynamic_ages.rs` to read from `GameData`.

---

## `GameData` Fields with Zero Live Readers

Checked across non-test `src/**` in `v2/crates/{sim-rules,sim-combat,sim-world,sim-story,sim-session}/` (`96` total `pub` fields on `GameData` in `v2/crates/sim-data/src/registry.rs:76-271`):

### A. Zero hits in all 5 sim crates (`14` / `96`)
| Field | Source JSON | Reads outside 5 sim crates | Notes |
|---|---|---|---|
| `active_files` | loader metadata | none | Only exposed via `active_file_count()` |
| `dao_prep_choices` | `dao.json` | tests only (`loader_and_assets.rs`) | `combat_engine.prep_choices` used instead |
| `clans` | `world_history.json` | tests only (`loader_and_assets.rs`) | 9 clans ingested, never spawned |
| `vfx_archetypes` | `vfx_recipes.json` | `v2/edge/sim-cli/src/main.rs` | Unused in all 5 sim crates |
| `cast_ratings_count` | `cast_ratings.json` | tests only | Redundant with `cast_ratings.entries.len()` |
| `history_people_count` | `world_history.json` | tests only | Redundant with `world_history.people.len()` |
| `cast_ratings` | `cast_ratings.json` | tests only (`full_85_stems_parity.rs`) | 1,895 precomputed ratings never loaded into worldgen |
| `land_element_means` | `world_provinces.json` | tests only | 5 land element means unused |
| `world_map_config` | `world_map.json` | tests only | `land`, `match_rules`, `climate_index` unused |
| `npc_relationships` | `npc_relationships.json` | tests only | Relationship knobs never read from `GameData` |
| `session_advisor` | `session_advisor.json` | tests only | Advisor warning thresholds never read |
| `combat_reference_fighters` | `combat_reference_fighters.json` | tests only | Reference pools (`typical`, `top_end`, `top_end_the_tu`) unused |
| `l10n_config` | `l10n_config.json` | tests only | Locale fallback/typography rules unused |
| `presentation` | 9 presentation JSONs | tests only | `audio_config`, `dao_do_edge_styles`, `dao_do_halos`, `sfx_recipes`, `tile_biome_art`, `ui_hud`, `ui_symbols`, `ui_terms`, `ui_windows` |

### B. Effectively unread (`1` — cloned into cache only)
| Field | Clone site | Readers after clone |
|---|---|---|
| `quest_rules` | `v2/crates/sim-story/src/data_cache.rs:99` | **0 readers** across all 5 sim crates (`CachedStoryData.quest_rules` is never accessed). Note: `CachedStoryData.raw_scripted_events` (`data_cache.rs:27`) also has **0 readers**. |

### C. Notable unread sub-fields inside "live" structs
- `traits_meta`: `calling_weights`, `retired_fates`, `path_root_bonds`, `policy_hooks`, `verb_hooks`, `config` (`0` hits; only `opposed_v2` is read).
- `world_history`: `living_cast_by_realm`, `depth_sects` (`0` hits across the 5 sim crates; `fallen_sects` and `hidden_slots` *are* read via wrapped lines in `worldgen_history.rs`).
- `world_map_meta`: `grid`, `map_version`, `mu`, `biome_ids`, `feature_bits`, `features` (`0` hits; only `km_per_tile` and `great_sect_keys` are read).

---

## P2 Findings (Metadata, Narrowing, Doc Drift, Test Gaps)

1. **`l10n.rs:44` retains raw `serde_json::Value`:** `pub entries: OrdMap<String, Value>` contradicts `v2/crates/sim-data/src/lib.rs:4` ("Raw `serde_json::Value` trees are dropped immediately after typing"). Convert to `DataVal` if keeping consistency.
2. **`registry.rs:79` stale doc comment:** States `w_meta` is "validated against `data_summary.json`", but `GameData::load` (`registry.rs:305-326`) never reads or checks `data_summary.json`.
3. **`items_named.json` #298 (`metal-heaven-minted-coin`) type mismatch:** JSON has `"npc": false` (`bool`), parsed with `opt_str` at `v2/crates/sim-data/src/ingest_items.rs:70` -> `""`. Change `NamedItemDef.npc` (`defs_items.rs:12`) to `bool` (or `Option<DataVal>`).
4. **Minor dropped metadata fields:** `world_place_lore.json` top-level `status` (`ingest_world.rs:598` — also drops `places[].new`, present on `1,240/1,494` entries); `cast_ratings.json` top-level `count` & `world_data_version`; `dao_do_map.json` top-level `map` (`"v5-frozen-2026-11-19"`) & `layout` (`"v5-layout-2026-11-20.json"`); `dao.json` top-level `baseline`; `npc_emergent_arcs.json` top-level `version`.
5. **Silent `f64 -> f32` narrowing:** `CombatArtDef.{cooldown,cost_share}`, `DaoDoNodeDef.{x,y}`, `DaoFacetDef.angle_deg`, `DaoNodeDef.{x,y}`, `SideTreeNodeDef.{x,y}`, `PlaceDef.{elevation_km,livability,density,danger}`, `StaticProvinceDef.{elev_mean,elev_max}`, `TraitDef.weight`, `StoryDef.budget_mult`, `StoryEventDef.weight`, `EventTemplateDef.weight`, `QuestTemplateDef.weight`. Low risk for coordinates/weights, but `cooldown`/`cost_share` enter deterministic combat math (verify float-exact parity vs v1 `float` = `f64`).
6. **`full_85_stems_parity.rs` coverage blind spots:** Checks only top-level collection lengths and a handful of spot samples; it never asserts field-level non-emptiness or JSON types for `host_dao`, `common_ward`, `bonus.mods`, `opposed`, `events[].tier`/`famous`, `people[].tier`, `sub_b_v`, `fallback`, `stages[].text`, `feature_bits`, `exclude_cast_keys`, or `incompatible`/`mutually_exclusive_with`.

---

## Verified Clean Checks (No Issues Found)

- All `88` `assets/data/*.json` files are accounted for in `GameData::ingest_stem` (`85` ingested, `3` explicitly excluded non-gameplay stems, unknown stems return `Err`).
- `strip_doc_map` / `strip_doc_omit_map` (`ingest_util.rs:193,207`): scanned all `88` JSONs for `_*`-prefixed keys; only doc keys (`_doc`, `_why`, `_variants_doc`, `_co_duyen_doc`, `_site_grade_doc`, `_resource_boxes`, `_retired_traits_per_person`) exist — zero gameplay keys stripped.
- Zero empty or duplicate intern keys found across `items_sets`, `items_named`, `items_cong_phap`, `items_herbs`, `items_materials`, `items_recipes`, `items_treasures`, `crafting_diagrams`, `crafting_formations`, `crafting_talismans`, `tribulation_bosses`, `glossary`, `world_continent.{places,regions}`, `world_provinces`, `world_history.{people,sects,clans,fallen_sects,legendary_items,hidden_slots,tile_secrets,beasts}`, `events_stories.{stories,events}`, `events_hooks`, `events_templates`, `events_cultivation`, `world_scripted_events`, `cast_life_events.scenarios`, `quest_templates`, `npc_interactions`, `npc_emergent_arcs`, `dao_do_capabilities`, `meta_achievements`, and all 10 `traits` categories.
- `dao.json` packed tables (`301` ways, `44,599` nodes, `60,251` edges): `0` bad node parses, `0` bad `mod_row` indices, `0` bad `mods_pack` parts, exact `node_count` and `edge_count` sums match, `nodes_pack` tab col counts `1..=9` match `parse_dao_nodes_pack`, `effect_tier` codes `{"M","m","K","E"}` all mapped, `max mods_pack lines = 35` (well below `u16::MAX`).
- `combat_effects.json`: `max counters = 10`, `max records = 15` (no `u16` overflow), `0` multi-key/non-dict `records.do` entries, `free_slots`/`pool_more`/`stack_alias` all match target types.
- `npc_dialogue_lines.json`: `person_lines` (`1,804` leaves) and `lines` (`463` leaves) are uniformly `dict -> dict -> list[str]` with `0` non-string elements.
- `world_provinces.json`: `0` negative `tiles`/`river_tiles`/`road_tiles`/`slots`/`development`/`buildings[].level`.
- `combat_library.items.wards`: `0` extra top-level keys beyond `{id, name, fields, not_run}`.
