//! Real `CodexStateView` builder exposing ALL 10 books (`meta_codex.json`) and ALL 50
//! achievements (`meta_achievements.json`) with zero truncation caps.

use serde_json::Value;
use sim_api::{CodexEntryDto, CodexStateView, PastLifeDto};
use sim_combat::tribulation_rules::realm_slug_index;
use sim_data::{AchievementDef, DataVal, GameData, PersonRecord};
use sim_state::{SessionState, WorldDb};

use super::{json_str, len_u32, resolve_person_id};

/// Builds live [`CodexStateView`] exposing ALL 10 books from `gd.meta_codex` and ALL 50
/// achievements from `gd.meta_achievements` with zero truncation caps.
#[must_use]
pub fn build_codex_state(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> CodexStateView {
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
        push_codex_entries(data, &mut entries);
    }

    let past_lives: Vec<PastLifeDto> = session
        .past_ties
        .iter()
        .enumerate()
        .map(|(idx, val)| {
            let name = json_str(Some(val), "name").unwrap_or_else(|| format!("Life {}", idx + 1));
            let peak = json_str(Some(val), "realm").unwrap_or_else(|| "Qi Refining".to_owned());
            let ending =
                json_str(Some(val), "death_cause").unwrap_or_else(|| "Recorded".to_owned());
            entries.push(CodexEntryDto {
                entry_id: format!("life:{}", idx + 1),
                book: "lives".to_owned(),
                title: name.clone(),
                summary: format!("{peak} · {ending}"),
                state: "known".to_owned(),
            });
            PastLifeDto {
                life_number: (idx + 1) as u32,
                name,
                origin_id: json_str(Some(val), "origin").unwrap_or_else(|| "wanderer".to_owned()),
                peak_realm: peak,
                years_lived: val.get("age").and_then(Value::as_f64).unwrap_or(0.0),
                ending,
            }
        })
        .collect();

    let achievements: Vec<String> = gd
        .filter(|d| !d.meta_achievements.achievements.is_empty())
        .map(|d| {
            d.meta_achievements
                .achievements
                .iter()
                .map(|(_, _, a)| {
                    if achievement_unlocked(a, player, session, db, d) {
                        format!("{} [unlocked]", a.name)
                    } else {
                        a.name.clone()
                    }
                })
                .collect()
        })
        .unwrap_or_default();

    let unlocked_origins: Vec<String> = gd
        .and_then(|d| {
            d.character_attributes
                .sections
                .get(&"origins".to_owned())
                .and_then(DataVal::as_list)
        })
        .map(|list| {
            list.iter()
                .filter_map(|o| o.get("id").and_then(DataVal::as_str).map(str::to_owned))
                .collect()
        })
        .unwrap_or_default();

    let total_count = len_u32(entries.len());
    let discovered_count = len_u32(entries.iter().filter(|e| e.state != "unknown").count());

    CodexStateView {
        books,
        discovered_count,
        total_count,
        achievements,
        unlocked_origins,
        entries,
        past_lives,
    }
}

fn push_codex_entries(data: &GameData, entries: &mut Vec<CodexEntryDto>) {
    for (_, key, r) in data.items_recipes.recipes.iter() {
        entries.push(CodexEntryDto {
            entry_id: format!("recipe:{key}"),
            book: "recipes".to_owned(),
            title: r.name.clone(),
            summary: r.desc.clone(),
            state: "seen".to_owned(),
        });
    }
    for v in &data.character_elements.variants {
        let vid = v.get("id").and_then(DataVal::as_str).unwrap_or("");
        if !vid.is_empty() {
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
                state: "seen".to_owned(),
            });
        }
    }
    for (_, key, s) in data.world_history.tile_secrets.iter() {
        entries.push(CodexEntryDto {
            entry_id: format!("secret:{key}"),
            book: "secrets".to_owned(),
            title: s.name.clone(),
            summary: s.lore.clone(),
            state: "unknown".to_owned(),
        });
    }
    for (_, key, h) in data.world_history.people.iter() {
        entries.push(CodexEntryDto {
            entry_id: format!("cast:{key}"),
            book: "cast".to_owned(),
            title: h.name.clone(),
            summary: h.role.clone(),
            state: "seen".to_owned(),
        });
    }
    for ev in &data.world_history.events {
        entries.push(CodexEntryDto {
            entry_id: format!("history:{}", ev.id),
            book: "history".to_owned(),
            title: format!("Y{}: {}", ev.year, ev.kind),
            summary: ev.text_en.clone(),
            state: "seen".to_owned(),
        });
    }
    for (_, key, t) in data.items_cong_phap.templates.iter() {
        entries.push(CodexEntryDto {
            entry_id: format!("technique:{key}"),
            book: "techniques".to_owned(),
            title: t.name.clone(),
            summary: format!("Tier {} {}", t.tier, t.tech_kind),
            state: "seen".to_owned(),
        });
    }
    for (_, key, it) in data.named_items.iter() {
        entries.push(CodexEntryDto {
            entry_id: format!("item:{key}"),
            book: "items".to_owned(),
            title: it.name.clone(),
            summary: it.lore.clone(),
            state: "seen".to_owned(),
        });
    }
    for (_, key, b) in data.world_history.beasts.iter() {
        entries.push(CodexEntryDto {
            entry_id: format!("beast:{key}"),
            book: "beasts".to_owned(),
            title: b.name_hv.clone(),
            summary: b.species.clone(),
            state: "seen".to_owned(),
        });
    }
    for (_, key, h) in data.items_herbs.herbs.iter() {
        entries.push(CodexEntryDto {
            entry_id: format!("herb:{key}"),
            book: "herbs".to_owned(),
            title: h.name.clone(),
            summary: h.desc.clone(),
            state: "seen".to_owned(),
        });
    }
}

fn achievement_unlocked(
    ach: &AchievementDef,
    player: Option<&PersonRecord>,
    session: &SessionState,
    db: &WorldDb,
    gd: &GameData,
) -> bool {
    let Some(p) = player else { return false };
    let cond = &ach.condition;
    match cond.get(&"type".to_owned()).and_then(DataVal::as_str) {
        Some("realm") => {
            let slug = cond
                .get(&"realm".to_owned())
                .and_then(DataVal::as_str)
                .unwrap_or("");
            let need = realm_slug_index(gd, slug).unwrap_or(99);
            let age_ok = cond
                .get(&"max_age".to_owned())
                .and_then(DataVal::as_f64)
                .is_none_or(|mx| p.age <= mx);
            p.realm_index >= need && age_ok
        }
        Some("age") => cond
            .get(&"age".to_owned())
            .and_then(DataVal::as_f64)
            .is_some_and(|need| p.age >= need),
        Some("skill") => {
            let sk = cond
                .get(&"skill".to_owned())
                .and_then(DataVal::as_str)
                .unwrap_or("");
            let lv = cond
                .get(&"level".to_owned())
                .and_then(DataVal::as_i64)
                .unwrap_or(99);
            p.skills
                .as_ref()
                .and_then(|m| m.get(&sk.to_owned()))
                .is_some_and(|e| e.level >= lv)
        }
        Some("abode_grade") => {
            let need = cond
                .get(&"grade".to_owned())
                .and_then(DataVal::as_i64)
                .unwrap_or(99);
            p.abode_grade.unwrap_or(0) >= need
        }
        Some("dao_do") => {
            let nodes_ok = cond
                .get(&"nodes".to_owned())
                .and_then(DataVal::as_i64)
                .is_none_or(|n| p.tree_nodes.len() as i64 >= n);
            nodes_ok && !cond.contains_key(&"keystones".to_owned())
        }
        Some("beasts") => {
            let need = cond
                .get(&"count".to_owned())
                .and_then(DataVal::as_i64)
                .unwrap_or(1);
            let owned = db
                .living()
                .iter()
                .filter(|&&id| {
                    db.people
                        .get(id)
                        .is_some_and(|b| b.is_beast && b.owner_id.as_deref() == Some(p.id.as_str()))
                })
                .count() as i64;
            owned >= need
        }
        Some("insect_colonies") => {
            let need = cond
                .get(&"count".to_owned())
                .and_then(DataVal::as_i64)
                .unwrap_or(1);
            let cnt = p
                .insect_colonies
                .as_ref()
                .and_then(Value::as_array)
                .map_or(0, Vec::len) as i64;
            cnt >= need
        }
        Some("continue_generation") => {
            let need = cond
                .get(&"min_gen".to_owned())
                .and_then(DataVal::as_i64)
                .unwrap_or(99);
            session.fated_continue_generation >= need
        }
        Some("milestone") => {
            let ms = cond
                .get(&"milestone".to_owned())
                .and_then(DataVal::as_str)
                .unwrap_or("");
            p.player_milestones
                .as_ref()
                .and_then(|v| v.get(ms))
                .and_then(Value::as_bool)
                .unwrap_or(false)
        }
        _ => false,
    }
}
