//! Real `CodexStateView` builder exposing ALL 10 books (`meta_codex.json`) and strictly
//! earned achievements (`meta_achievements.json`) matching v1 `achievements.gd`.

use serde_json::Value;
use sim_api::{CodexAchievementDto, CodexEntryDto, CodexStateView, PastLifeDto};
use sim_core::OrdMap;
use sim_data::{DataVal, GameData, PersonRecord};
use sim_state::{SessionState, WorldDb};

use super::super::{Lang, extract_root_state, item_template_id, zh_name};
use super::lifecycle_achievements::{
    AchievementEvalCtx, achievement_unlocked_with_ctx, origin_is_unlocked,
    persisted_achievement_ids,
};
use super::lifecycle_extra::codex_achievement_eligibility;
use super::{json_str, len_u32, resolve_person_id};

/// Builds live [`CodexStateView`] exposing ALL 10 books from `gd.meta_codex`, real discovery
/// state per entry (masking unknown secrets), and ONLY unlocked achievements.
#[must_use]
pub fn build_codex_state(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> CodexStateView {
    build_codex_state_with_locale(session, db, gd, "")
}

/// Builds the codex like [`build_codex_state`] with summaries and masks in `locale`
/// (`RC15-5C-29`, `RC15-5C-30`).
#[must_use]
pub fn build_codex_state_with_locale(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> CodexStateView {
    let lang = Lang::of(locale);
    let books: Vec<String> = gd
        .filter(|d| !d.meta_codex.books.is_empty())
        .map(|d| d.meta_codex.books.iter().map(|b| b.id.clone()).collect())
        .unwrap_or_else(|| {
            [
                "recipes",
                "variants",
                "secrets",
                "cast",
                "history",
                "techniques",
                "items",
                "beasts",
                "herbs",
                "lives",
            ]
            .into_iter()
            .map(str::to_owned)
            .collect()
        });

    let mut entries = Vec::new();
    let player = resolve_person_id(None, session, db).and_then(|id| db.people.get(id));
    if let Some(data) = gd {
        push_codex_entries(data, (session, lang), db, player, &mut entries);
        // RC16-5C-11: mask EVERY `state == "unknown"` entry unconditionally across ALL Codex books
        // (`recipes`, `variants`, `secrets`, `cast`, `history`, `techniques`, `items`, `beasts`,
        // `herbs`) with locale-aware mask and empty summary (`codex.gd:266-289`).
        let mask = lang.pick("???", "???", "？？？");
        for e in entries.iter_mut().filter(|e| e.state == "unknown") {
            mask.clone_into(&mut e.title);
            e.summary.clear();
        }
    }

    let past_lives: Vec<PastLifeDto> = session
        .past_ties
        .iter()
        .enumerate()
        .map(|(idx, val)| {
            let is_lineage = json_str(Some(val), "kind").as_deref() == Some("lineage");
            let name = json_str(Some(val), "name")
                .or_else(|| json_str(Some(val), "from_name"))
                .unwrap_or_else(|| format!("{} {}", lang.pick("Life", "Kiếp", "第世"), idx + 1));
            let peak = json_str(Some(val), "realm").unwrap_or_else(|| {
                if is_lineage {
                    lang.pick("Predecessor", "Tiền bối", "先辈").to_owned()
                } else {
                    lang.pick("Qi Refining", "Luyện Khí", "炼气").to_owned()
                }
            });
            let ending = json_str(Some(val), "death_cause").unwrap_or_else(|| {
                if let Some(y) = val.get("year").and_then(Value::as_i64) {
                    format!(
                        "{} {y}",
                        lang.pick("Passed in Year", "Tọa hóa năm", "坐化之年")
                    )
                } else {
                    lang.pick("Recorded", "Đã ghi chép", "已记载").to_owned()
                }
            });
            entries.push(CodexEntryDto {
                entry_id: format!("life:{}", idx + 1),
                book: "lives".to_owned(),
                title: name.clone(),
                summary: format!("{peak} · {ending}"),
                state: "known".to_owned(),
            });
            let life_age = val.get("age").and_then(Value::as_f64).unwrap_or(0.0);
            let cause = json_str(Some(val), "death_cause").or_else(|| json_str(Some(val), "cause"));
            let epitaph = json_str(Some(val), "epitaph");
            let realm_index = val
                .get("realm_index")
                .or_else(|| val.get("peak_realm_index"))
                .and_then(Value::as_i64)
                .map(|r| r as i32);
            let mode =
                json_str(Some(val), "mode").or_else(|| json_str(Some(val), "playthrough_mode"));
            let karma_earned = val
                .get("karma_earned")
                .or_else(|| val.get("karma"))
                .and_then(Value::as_i64)
                .map(|k| k as i32);
            let achievements_earned = val
                .get("achievements_earned")
                .and_then(Value::as_u64)
                .map(|n| n as u32)
                .or_else(|| {
                    val.get("achievements")
                        .and_then(Value::as_array)
                        .map(|a| len_u32(a.len()))
                });
            PastLifeDto {
                life_number: (idx + 1) as u32,
                name,
                origin_id: json_str(Some(val), "origin")
                    .unwrap_or_else(|| if is_lineage { "lineage" } else { "wanderer" }.to_owned()),
                peak_realm: peak,
                years_lived: life_age,
                ending,
                realm_index,
                mode,
                age: Some(life_age),
                karma_earned,
                achievements_earned,
                cause,
                epitaph,
            }
        })
        .collect();

    // IC-W16-M1-09 & RC16-5C-06/23: emit structured `achievement_rows` with canonical ASCII IDs
    // across all 50 catalog achievements (unioning live evaluation with persisted unlocks), while
    // retaining legacy `achievements: Vec<String>` (unlocked entries) for backwards compatibility.
    let mut unlocked_ids: OrdMap<String, ()> = OrdMap::new();
    let persisted_set: Vec<String> = player
        .map(|p| persisted_achievement_ids(p, session))
        .unwrap_or_default();
    let mut achievements_total = 0_u32;
    let mut achievement_rows: Vec<CodexAchievementDto> = Vec::new();
    let mut achievements: Vec<String> = Vec::new();
    if let Some(d) = gd.filter(|d| !d.meta_achievements.achievements.is_empty()) {
        achievements_total = len_u32(d.meta_achievements.achievements.len());
        let ach_ctx = AchievementEvalCtx::build(player, session, db, d);
        for (_, _, a) in d.meta_achievements.achievements.iter() {
            let unlocked = achievement_unlocked_with_ctx(a, player, session, db, d, &ach_ctx)
                || persisted_set.iter().any(|pid| pid == &a.id);
            let loc_name = d
                .l10n_str(locale, "meta_achievements", &a.id, "name")
                .unwrap_or(a.name.as_str())
                .to_owned();
            if unlocked {
                unlocked_ids.insert(a.id.clone(), ());
                // Keep legacy `achievements` on canonical catalog `a.name` for backwards
                // compatibility while `achievement_rows[].name` carries localized titles (`RC17-5C-07`).
                achievements.push(a.name.clone());
            }
            let loc_desc = d
                .l10n_str(locale, "meta_achievements", &a.id, "desc")
                .unwrap_or(a.desc.as_str())
                .to_owned();
            let earned_meta = unlocked
                .then(|| {
                    player
                        .and_then(|p| p.extras.get("achievements_meta"))
                        .or_else(|| session.knowledge.get("achievements_meta"))
                        .and_then(|m| m.get(&a.id))
                        .and_then(Value::as_str)
                        .map(str::to_owned)
                })
                .flatten();
            achievement_rows.push(CodexAchievementDto {
                id: a.id.clone(),
                name: loc_name,
                unlocked,
                category: (!a.category.is_empty()).then(|| a.category.clone()),
                desc: (!loc_desc.is_empty()).then_some(loc_desc),
                earned_meta,
                requires_one_life: Some(a.one_life),
                requires_tribulation: Some(a.requires_tribulation),
            });
        }
    }

    let unlocked_origins: Vec<String> = gd
        .and_then(|d| {
            d.character_attributes
                .sections
                .get("origins")
                .and_then(DataVal::as_list)
        })
        .map(|list| {
            list.iter()
                .filter(|o| origin_is_unlocked(o, &unlocked_ids, session))
                .filter_map(|o| o.get("id").and_then(DataVal::as_str).map(str::to_owned))
                .collect()
        })
        .unwrap_or_default();

    let total_count = len_u32(entries.len());
    let discovered_count = len_u32(entries.iter().filter(|e| e.state != "unknown").count());

    let (eligibility_ok, eligibility_reasons) = codex_achievement_eligibility(player, session, db);
    let karma_total = session
        .karma
        .clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32;

    CodexStateView {
        books,
        discovered_count,
        total_count,
        achievements,
        unlocked_origins,
        entries,
        past_lives,
        achievements_total,
        achievement_rows,
        karma_total: Some(karma_total),
        playthrough_mode: Some(session.playthrough_mode.clone()),
        eligibility_ok: Some(eligibility_ok),
        eligibility_reasons: (!eligibility_reasons.is_empty()).then_some(eligibility_reasons),
    }
}

fn knowledge_has_key(session: &SessionState, bucket: &str, key: &str) -> bool {
    let Some(val) = session.knowledge.get(bucket) else {
        return false;
    };
    match val {
        Value::Object(map) => map.get(key).is_some_and(|v| v != &Value::Bool(false)),
        Value::Array(arr) => arr.iter().any(|v| v.as_str() == Some(key)),
        _ => false,
    }
}

fn push_codex_entries(
    data: &GameData,
    (session, lang): (&SessionState, Lang),
    db: &WorldDb,
    player: Option<&PersonRecord>,
    entries: &mut Vec<CodexEntryDto>,
) {
    let known_recipes = player
        .and_then(|p| p.extras.get("known_recipes"))
        .and_then(Value::as_array);
    let owned_items: Vec<&sim_data::ItemRecord> = player.map_or_else(Vec::new, |p| {
        db.items_by_owner(&p.id)
            .iter()
            .filter_map(|iid| db.items.get(*iid))
            .filter(|it| crate::views::is_item_not_lost_or_destroyed(it))
            .collect()
    });
    let root = player.map(extract_root_state);
    let found_secrets = session.knowledge.get("found");

    let entry_state = |known: bool, seen_key: &str| -> &'static str {
        if known {
            "known"
        } else if knowledge_has_key(session, "seen", seen_key) {
            "seen"
        } else {
            "unknown"
        }
    };

    for (_, key, r) in data.items_recipes.recipes.iter() {
        let known = known_recipes.is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some(key)))
            || knowledge_has_key(session, "known", &format!("recipe:{key}"));
        let state = entry_state(known, &format!("recipe:{key}"));
        entries.push(CodexEntryDto {
            entry_id: format!("recipe:{key}"),
            book: "recipes".to_owned(),
            title: r.name.clone(),
            summary: r.desc.clone(),
            state: state.to_owned(),
        });
    }
    // Non-alchemy crafting catalogues: diagrams, talisman patterns, craftable blueprints (`RC505-P2-17`).
    for (_, key, dg) in data.crafting_diagrams.diagrams.iter() {
        let known = player.is_some_and(|p| {
            p.known_diagrams.iter().any(|d| {
                d.as_str() == Some(key) || d.get("id").and_then(Value::as_str) == Some(key)
            })
        }) || knowledge_has_key(session, "known", &format!("diagram:{key}"))
            || knowledge_has_key(session, "known", &format!("recipe:{key}"));
        let state = entry_state(known, &format!("diagram:{key}"));
        let title = if let Some(zh) = zh_name(&dg.fields).filter(|_| lang == Lang::Zh) {
            zh.to_owned()
        } else if dg.name.is_empty() || (lang == Lang::Vi && !dg.name_vi.is_empty()) {
            dg.name_vi.clone()
        } else {
            dg.name.clone()
        };
        entries.push(CodexEntryDto {
            entry_id: format!("diagram:{key}"),
            book: "recipes".to_owned(),
            title,
            summary: match lang {
                Lang::Vi => format!("Trận đồ phẩm {}", dg.grade),
                Lang::Zh => format!("{}品阵图", dg.grade),
                Lang::En => format!("Grade {} formation diagram", dg.grade),
            },
            state: state.to_owned(),
        });
    }
    for (_, key, tf) in data.crafting_talismans.talismans.iter() {
        let known = player.is_some_and(|p| {
            p.known_talisman_patterns
                .iter()
                .any(|v| v.as_str() == Some(key))
        }) || knowledge_has_key(session, "known", &format!("talisman_pattern:{key}"))
            || knowledge_has_key(session, "known", &format!("recipe:{key}"));
        let state = entry_state(known, &format!("talisman_pattern:{key}"));
        let title = if let Some(zh) = zh_name(&tf.fields).filter(|_| lang == Lang::Zh) {
            zh.to_owned()
        } else if tf.name_en.is_empty() || lang == Lang::Vi {
            tf.name.clone()
        } else {
            tf.name_en.clone()
        };
        entries.push(CodexEntryDto {
            entry_id: format!("talisman_pattern:{key}"),
            book: "recipes".to_owned(),
            title,
            summary: tf
                .fields
                .get("desc")
                .and_then(DataVal::as_str)
                .unwrap_or(lang.pick("Talisman pattern", "Phù văn", "符箓图样"))
                .to_owned(),
            state: state.to_owned(),
        });
    }
    // RC16-5C-11: populate the 3 missing v1 `BOOK_RECIPES` sources (`codex.gd:422-445`):
    // `phu_bao_t{2..4}`, `crafting_formations`, and `items_artifacts.bases`.
    let pb_min_r = data
        .crafting_talismans
        .config
        .get("phu_bao")
        .and_then(|v| v.get("min_realm"))
        .and_then(DataVal::as_i64)
        .unwrap_or(2);
    let pb_count = data
        .crafting_talismans
        .config
        .get("phu_bao_pattern_rarities")
        .and_then(DataVal::as_list)
        .map_or(3, <[DataVal]>::len);
    for i in 0..pb_count {
        let pb_tier = pb_min_r + i as i64;
        let pb_pid = format!("phu_bao_t{pb_tier}");
        let known =
            player.is_some_and(|p| {
                p.known_talisman_patterns
                    .iter()
                    .any(|v| v.as_str() == Some(pb_pid.as_str()))
            }) || knowledge_has_key(session, "known", &format!("talisman_pattern:{pb_pid}"))
                || knowledge_has_key(session, "known", &format!("recipe:{pb_pid}"))
                || knowledge_has_key(session, "known", &pb_pid);
        let state = entry_state(known, &format!("talisman_pattern:{pb_pid}"));
        entries.push(CodexEntryDto {
            entry_id: format!("talisman_pattern:{pb_pid}"),
            book: "recipes".to_owned(),
            title: match lang {
                Lang::Vi => format!("Phù Bảo Đồ Phổ (T{pb_tier})"),
                Lang::Zh => format!("符宝图谱 (T{pb_tier})"),
                Lang::En => format!("Phu Bao Pattern (T{pb_tier})"),
            },
            summary: match lang {
                Lang::Vi => format!("Đồ phổ phong ấn Phù Bảo bậc {pb_tier}."),
                Lang::Zh => format!("第{pb_tier}阶符宝封印图谱。"),
                Lang::En => format!("Talisman Treasure sealing pattern for Tier {pb_tier}."),
            },
            state: state.to_owned(),
        });
    }
    for (_, key, fm) in data.crafting_formations.formations.iter() {
        let known = player.is_some_and(|p| {
            p.formations
                .as_ref()
                .and_then(Value::as_object)
                .is_some_and(|m| m.contains_key(key))
        }) || knowledge_has_key(session, "known", &format!("formation:{key}"))
            || knowledge_has_key(session, "known", &format!("recipe:{key}"));
        let state = entry_state(known, &format!("formation:{key}"));
        entries.push(CodexEntryDto {
            entry_id: format!("formation:{key}"),
            book: "recipes".to_owned(),
            title: if fm.name.is_empty() {
                key.to_owned()
            } else {
                fm.name.clone()
            },
            summary: lang
                .pick(
                    "Abode formation blueprint.",
                    "Trận pháp động phủ.",
                    "洞府阵法图谱。",
                )
                .to_owned(),
            state: state.to_owned(),
        });
    }
    for base_val in &data.items_artifacts.bases {
        let Some(bid) = base_val
            .get("id")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
        else {
            continue;
        };
        let known = owned_items.iter().any(|o| o.base.as_deref() == Some(bid))
            || knowledge_has_key(session, "known", &format!("artifact_base:{bid}"))
            || knowledge_has_key(session, "known", &format!("recipe:{bid}"));
        let state = entry_state(known, &format!("artifact_base:{bid}"));
        entries.push(CodexEntryDto {
            entry_id: format!("artifact_base:{bid}"),
            book: "recipes".to_owned(),
            title: base_val
                .get("name")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or(bid)
                .to_owned(),
            summary: base_val
                .get("desc")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned(),
            state: state.to_owned(),
        });
    }
    let rarity_offset = data
        .items_artifacts
        .named
        .get("rarity_offset")
        .and_then(DataVal::as_i64)
        .unwrap_or(1);
    let unique_rarity_min = data
        .items_artifacts
        .named
        .get("unique_rarity_min")
        .and_then(DataVal::as_i64)
        .unwrap_or(5);
    for (_, key, ni) in data.named_items.iter() {
        let is_implicit_unique = (i64::from(ni.grade) + rarity_offset) >= unique_rarity_min;
        let craftable = !ni.unique
            && !is_implicit_unique
            && (ni.sources.is_empty() || ni.sources.iter().any(|s| s.as_str() == Some("craft")));
        if !craftable {
            continue;
        }
        let known = player
            .is_some_and(|p| p.known_blueprints.iter().any(|v| v.as_str() == Some(key)))
            || knowledge_has_key(session, "known", &format!("blueprint:{key}"));
        let state = entry_state(known, &format!("blueprint:{key}"));
        entries.push(CodexEntryDto {
            entry_id: format!("blueprint:{key}"),
            book: "recipes".to_owned(),
            title: ni.name.clone(),
            summary: ni.lore.clone(),
            state: state.to_owned(),
        });
    }
    for v in &data.character_elements.variants {
        let vid = v.get("id").and_then(DataVal::as_str).unwrap_or("");
        if !vid.is_empty() {
            let known = root
                .as_ref()
                .is_some_and(|rt| rt.variants.contains_key(vid))
                || knowledge_has_key(session, "known", &format!("variant:{vid}"));
            let state = entry_state(known, &format!("variant:{vid}"));
            entries.push(CodexEntryDto {
                entry_id: format!("variant:{vid}"),
                book: "variants".to_owned(),
                title: v
                    .get("name")
                    .and_then(DataVal::as_str)
                    .unwrap_or(vid)
                    .to_owned(),
                summary: v
                    .get("desc")
                    .and_then(DataVal::as_str)
                    .unwrap_or("")
                    .to_owned(),
                state: state.to_owned(),
            });
        }
    }
    for (_, key, s) in data.world_history.tile_secrets.iter() {
        let discovered = found_secrets.is_some_and(|v| match v {
            Value::Object(m) => m.contains_key(key),
            Value::Array(a) => a.iter().any(|e| e.as_str() == Some(key)),
            _ => false,
        }) || knowledge_has_key(session, "known", &format!("secret:{key}"));
        let mask = lang.pick("???", "???", "？？？");
        let (title, summary, state) = if discovered {
            (s.name.clone(), s.lore.clone(), "known")
        } else {
            (mask.to_owned(), String::new(), "unknown")
        };
        entries.push(CodexEntryDto {
            entry_id: format!("secret:{key}"),
            book: "secrets".to_owned(),
            title,
            summary,
            state: state.to_owned(),
        });
    }
    for (_, key, hs) in data.world_history.hidden_slots.iter() {
        let discovered = found_secrets.is_some_and(|v| match v {
            Value::Object(m) => m.contains_key(key),
            Value::Array(a) => a.iter().any(|e| e.as_str() == Some(key)),
            _ => false,
        }) || knowledge_has_key(session, "known", &format!("hidden_slot:{key}"))
            || knowledge_has_key(session, "known", &format!("secret:{key}"));
        let mask = lang.pick("???", "???", "？？？");
        let (title, summary, state) = if discovered {
            (hs.name.clone(), hs.lore.clone(), "known")
        } else {
            (mask.to_owned(), String::new(), "unknown")
        };
        entries.push(CodexEntryDto {
            entry_id: format!("hidden_slot:{key}"),
            book: "secrets".to_owned(),
            title,
            summary,
            state: state.to_owned(),
        });
    }
    for (_, key, h) in data.world_history.people.iter() {
        let met = db
            .people
            .iter()
            .any(|(_, p)| p.cast_key.as_deref() == Some(key) && p.met_player == Some(true))
            || knowledge_has_key(session, "known", &format!("cast:{key}"));
        let state = entry_state(met, &format!("cast:{key}"));
        let mask = lang.pick("???", "???", "？？？");
        let (title, summary) = if state == "unknown" {
            (mask.to_owned(), String::new())
        } else {
            (h.name.clone(), h.role.clone())
        };
        entries.push(CodexEntryDto {
            entry_id: format!("cast:{key}"),
            book: "cast".to_owned(),
            title,
            summary,
            state: state.to_owned(),
        });
    }
    for ev in &data.world_history.events {
        let hk = format!("history:{}", ev.id);
        let known = knowledge_has_key(session, "known", &hk);
        let state = entry_state(known, &hk);
        let mask = lang.pick("???", "???", "？？？");
        let (title, summary) = if state == "unknown" {
            (mask.to_owned(), String::new())
        } else {
            (
                format!("Y{}: {}", ev.year, ev.kind),
                if lang == Lang::Vi && !ev.text_vi.is_empty() {
                    ev.text_vi.clone()
                } else {
                    ev.text_en.clone()
                },
            )
        };
        entries.push(CodexEntryDto {
            entry_id: hk,
            book: "history".to_owned(),
            title,
            summary,
            state: state.to_owned(),
        });
    }
    for (_, key, t) in data.items_cong_phap.templates.iter() {
        let known = player.is_some_and(|p| {
            p.techniques.iter().any(|(tk, te)| {
                tk == key
                    || te
                        .def
                        .as_ref()
                        .is_some_and(|d| d.tech_id == key || d.name == t.name)
            })
        }) || knowledge_has_key(session, "known", &format!("technique:{key}"));
        let state = entry_state(known, &format!("technique:{key}"));
        entries.push(CodexEntryDto {
            entry_id: format!("technique:{key}"),
            book: "techniques".to_owned(),
            title: t.name.clone(),
            summary: format!(
                "{} {} {}",
                lang.pick("Tier", "Bậc", "阶"),
                t.tier,
                t.tech_kind
            ),
            state: state.to_owned(),
        });
    }
    for (_, key, it) in data.named_items.iter() {
        let known = player
            .is_some_and(|p| p.known_blueprints.iter().any(|v| v.as_str() == Some(key)))
            || owned_items
                .iter()
                .any(|o| o.named.as_deref() == Some(key) || item_template_id(o) == Some(key))
            || knowledge_has_key(session, "known", &format!("item:{key}"));
        let state = entry_state(known, &format!("item:{key}"));
        entries.push(CodexEntryDto {
            entry_id: format!("item:{key}"),
            book: "items".to_owned(),
            title: it.name.clone(),
            summary: it.lore.clone(),
            state: state.to_owned(),
        });
    }
    for (_, key, leg) in data.world_history.legendary_items.iter() {
        let known = owned_items
            .iter()
            .any(|o| o.named.as_deref() == Some(key) || item_template_id(o) == Some(key))
            || knowledge_has_key(session, "known", &format!("legendary:{key}"))
            || knowledge_has_key(session, "known", &format!("item:{key}"));
        let state = entry_state(known, &format!("legendary:{key}"));
        entries.push(CodexEntryDto {
            entry_id: format!("legendary:{key}"),
            book: "items".to_owned(),
            title: leg.name.clone(),
            summary: leg.story.clone(),
            state: state.to_owned(),
        });
    }
    for (_, key, tr) in data.items_treasures.iter() {
        let known = owned_items.iter().any(|o| item_template_id(o) == Some(key))
            || knowledge_has_key(session, "known", &format!("treasure:{key}"))
            || knowledge_has_key(session, "known", &format!("item:{key}"));
        let state = entry_state(known, &format!("treasure:{key}"));
        entries.push(CodexEntryDto {
            entry_id: format!("treasure:{key}"),
            book: "items".to_owned(),
            title: tr.name.clone(),
            summary: tr.desc.clone(),
            state: state.to_owned(),
        });
    }
    for (_, key, b) in data.world_history.beasts.iter() {
        let known = player.is_some_and(|p| {
            db.living().iter().any(|&bid| {
                db.people.get(bid).is_some_and(|bp| {
                    bp.is_beast
                        && bp.owner_id.as_deref() == Some(p.id.as_str())
                        && (bp.cast_key.as_deref() == Some(key)
                            || bp.species.as_deref() == Some(b.species.as_str()))
                })
            })
        }) || knowledge_has_key(session, "known", &format!("beast:{key}"));
        let state = entry_state(known, &format!("beast:{key}"));
        entries.push(CodexEntryDto {
            entry_id: format!("beast:{key}"),
            book: "beasts".to_owned(),
            title: b.name_hv.clone(),
            summary: b.species.clone(),
            state: state.to_owned(),
        });
    }
    if let Some(families) = data
        .creatures_linh_thu
        .config
        .get("beast_families")
        .and_then(DataVal::as_map)
    {
        for (fkey, fval) in families.iter() {
            let known = player.is_some_and(|p| {
                db.living().iter().any(|&bid| {
                    db.people.get(bid).is_some_and(|bp| {
                        bp.is_beast
                            && bp.owner_id.as_deref() == Some(p.id.as_str())
                            && bp
                                .family_id
                                .as_deref()
                                .or_else(|| bp.extras.get("family_id").and_then(Value::as_str))
                                == Some(fkey.as_str())
                    })
                })
            }) || knowledge_has_key(session, "known", &format!("beast_family:{fkey}"))
                || knowledge_has_key(session, "known", &format!("beast:{fkey}"));
            let state = entry_state(known, &format!("beast_family:{fkey}"));
            entries.push(CodexEntryDto {
                entry_id: format!("beast_family:{fkey}"),
                book: "beasts".to_owned(),
                title: fval
                    .get("name")
                    .and_then(DataVal::as_str)
                    .unwrap_or(fkey)
                    .to_owned(),
                summary: fval
                    .get("lore")
                    .or_else(|| fval.get("desc"))
                    .and_then(DataVal::as_str)
                    .unwrap_or("")
                    .to_owned(),
                state: state.to_owned(),
            });
        }
    }
    if let Some(species) = data
        .creatures_linh_trung
        .config
        .get("species")
        .and_then(DataVal::as_map)
    {
        for (skey, sval) in species.iter() {
            let known = player.is_some_and(|p| {
                p.insect_colonies
                    .as_ref()
                    .and_then(Value::as_array)
                    .is_some_and(|cols| {
                        cols.iter().any(|c| {
                            c.get("species_id")
                                .or_else(|| c.get("species"))
                                .and_then(Value::as_str)
                                == Some(skey.as_str())
                        })
                    })
            }) || knowledge_has_key(session, "known", &format!("insect:{skey}"))
                || knowledge_has_key(session, "known", &format!("beast:{skey}"));
            let state = entry_state(known, &format!("insect:{skey}"));
            entries.push(CodexEntryDto {
                entry_id: format!("insect:{skey}"),
                book: "beasts".to_owned(),
                title: sval
                    .get("name")
                    .and_then(DataVal::as_str)
                    .unwrap_or(skey)
                    .to_owned(),
                summary: sval
                    .get("lore")
                    .or_else(|| sval.get("desc"))
                    .and_then(DataVal::as_str)
                    .unwrap_or("")
                    .to_owned(),
                state: state.to_owned(),
            });
        }
    }
    for (_, key, h) in data.items_herbs.herbs.iter() {
        let known = owned_items.iter().any(|o| {
            o.kind.as_deref() == Some("herb")
                && (item_template_id(o) == Some(key)
                    || o.template.as_ref().and_then(Value::as_str) == Some(key))
        }) || knowledge_has_key(session, "known", &format!("herb:{key}"));
        let state = entry_state(known, &format!("herb:{key}"));
        entries.push(CodexEntryDto {
            entry_id: format!("herb:{key}"),
            book: "herbs".to_owned(),
            title: h.name.clone(),
            summary: h.desc.clone(),
            state: state.to_owned(),
        });
    }
}
