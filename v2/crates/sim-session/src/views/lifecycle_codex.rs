//! Real `CodexStateView` builder exposing ALL 10 books (`meta_codex.json`), account-level
//! `ACCOUNT_CODEX_KEYS` carryover (`T-087`), 1-pass indexed discovery sets (`T-147`), and
//! strictly earned achievements (`meta_achievements.json`) matching v1 `achievements.gd`.

#[path = "lifecycle_codex_index.rs"]
mod lifecycle_codex_index;

use std::collections::BTreeSet;

use lifecycle_codex_index::{CodexLookupSets, push_recipe_codex_entries};
use serde_json::Value;
use sim_api::{CodexAchievementDto, CodexEntryDto, CodexStateView, PastLifeDto};
use sim_core::OrdMap;
use sim_data::{DataVal, GameData, PersonRecord};
use sim_state::{SessionState, WorldDb};

use super::super::{Lang, extract_root_state};
use super::lifecycle_achievements::{
    AchievementEvalCtx, achievement_unlocked_with_ctx, origin_is_unlocked,
    persisted_achievement_ids,
};
use super::lifecycle_extra::{codex_achievement_eligibility_dto, collect_hoa_than_root_tiers};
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
/// (`RC15-5C-29`, `RC15-5C-30`, `T-087`, `T-147`).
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
    let persisted_set: BTreeSet<String> = player
        .map(|p| persisted_achievement_ids(p, session).into_iter().collect())
        .unwrap_or_default();
    let mut achievements_total = 0_u32;
    let mut achievement_rows: Vec<CodexAchievementDto> = Vec::new();
    let mut achievements: Vec<String> = Vec::new();
    if let Some(d) = gd.filter(|d| !d.meta_achievements.achievements.is_empty()) {
        achievements_total = len_u32(d.meta_achievements.achievements.len());
        let ach_ctx = AchievementEvalCtx::build(player, session, db, d);
        for (_, _, a) in d.meta_achievements.achievements.iter() {
            let unlocked = achievement_unlocked_with_ctx(a, player, session, db, d, &ach_ctx)
                || persisted_set.contains(&a.id);
            let loc_name = d
                .l10n_str(locale, "meta_achievements", &a.id, "name")
                .unwrap_or(a.name.as_str())
                .to_owned();
            if unlocked {
                unlocked_ids.insert(a.id.clone(), ());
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

    let eligibility = codex_achievement_eligibility_dto(player, session, db, gd);
    let hoa_than_root_tiers = collect_hoa_than_root_tiers(player, session, db);
    let eligibility_ok = eligibility.can_earn_normal;
    let eligibility_reasons =
        (!eligibility.reasons.is_empty()).then(|| eligibility.reasons.clone());
    let one_life_milestones =
        super::lifecycle_achievements::lifecycle_one_life::evaluate_one_life_milestones(
            player, session, db, gd, lang,
        );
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
        eligibility_reasons,
        eligibility: Some(eligibility),
        hoa_than_root_tiers: Some(hoa_than_root_tiers),
        one_life_milestones: (!one_life_milestones.is_empty()).then_some(one_life_milestones),
    }
}

fn push_codex_entries(
    data: &GameData,
    (session, lang): (&SessionState, Lang),
    db: &WorldDb,
    player: Option<&PersonRecord>,
    entries: &mut Vec<CodexEntryDto>,
) {
    let idx = CodexLookupSets::build(session, db, player);
    let root = player.map(extract_root_state);
    let mask = lang.pick("???", "???", "？？？");
    push_recipe_codex_entries(data, session, lang, &idx, entries);

    for v in &data.character_elements.variants {
        let vid = v.get("id").and_then(DataVal::as_str).unwrap_or("");
        if !vid.is_empty() {
            let vk = format!("variant:{vid}");
            let state = idx.resolve_state(
                session,
                "variants",
                &[vid, &vk],
                root.as_ref()
                    .is_some_and(|rt| rt.variants.contains_key(vid)),
                &[&vk],
                false,
            );
            entries.push(CodexEntryDto {
                entry_id: vk,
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
        let sk = format!("secret:{key}");
        let state = idx.resolve_state(
            session,
            "secrets",
            &[key, &sk],
            idx.found_secrets.contains(key),
            &[&sk],
            idx.clue_secrets.contains(key),
        );
        let region_name = sim_core::RegionId::from_u32(s.region)
            .and_then(|rid| db.regions.get(rid))
            .map(|r| r.name.as_str());
        let (title, summary) = match state {
            "unknown" => (mask.to_owned(), String::new()),
            "seen" => secret_rumor_display(&s.kind, region_name, lang),
            _ => (s.name.clone(), s.lore.clone()),
        };
        entries.push(CodexEntryDto {
            entry_id: sk,
            book: "secrets".to_owned(),
            title,
            summary,
            state: state.to_owned(),
        });
    }
    for (_, key, hs) in data.world_history.hidden_slots.iter() {
        let hk = format!("hidden_slot:{key}");
        let sk = format!("secret:{key}");
        let state = idx.resolve_state(
            session,
            "secrets",
            &[key, &hk, &sk],
            idx.found_secrets.contains(key),
            &[&hk, &sk],
            idx.clue_secrets.contains(key),
        );
        let region_name = hs
            .regions
            .first()
            .copied()
            .and_then(sim_core::RegionId::from_u32)
            .and_then(|rid| db.regions.get(rid))
            .map(|r| r.name.as_str());
        let (title, summary) = match state {
            "unknown" => (mask.to_owned(), String::new()),
            "seen" => secret_rumor_display(&hs.kind, region_name, lang),
            _ => (hs.name.clone(), hs.lore.clone()),
        };
        entries.push(CodexEntryDto {
            entry_id: hk,
            book: "secrets".to_owned(),
            title,
            summary,
            state: state.to_owned(),
        });
    }
    for (_, key, h) in data.world_history.people.iter() {
        let ck = format!("cast:{key}");
        let state = idx.resolve_state(
            session,
            "cast",
            &[key, &ck],
            idx.met_cast_keys.contains(key),
            &[&ck],
            false,
        );
        let (title, summary) = if state == "unknown" {
            (mask.to_owned(), String::new())
        } else {
            (h.name.clone(), h.role.clone())
        };
        entries.push(CodexEntryDto {
            entry_id: ck,
            book: "cast".to_owned(),
            title,
            summary,
            state: state.to_owned(),
        });
    }
    for ev in &data.world_history.events {
        let hk = format!("history:{}", ev.id);
        let state = idx.resolve_state(
            session,
            "history",
            &[ev.id.as_str(), &hk],
            idx.uncovered_history.contains(ev.id.as_str()),
            &[&hk],
            false,
        );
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
        let tk = format!("technique:{key}");
        let state = idx.resolve_state(
            session,
            "techniques",
            &[key, &tk],
            idx.known_tech_ids.contains(key) || idx.known_tech_names.contains(t.name.as_str()),
            &[&tk],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: tk,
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
        let ik = format!("item:{key}");
        let state = idx.resolve_state(
            session,
            "items",
            &[key, &ik],
            idx.known_blueprints.contains(key)
                || idx.owned_named.contains(key)
                || idx.owned_templates.contains(key),
            &[&ik],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: ik,
            book: "items".to_owned(),
            title: it.name.clone(),
            summary: it.lore.clone(),
            state: state.to_owned(),
        });
    }
    for (_, key, leg) in data.world_history.legendary_items.iter() {
        let lk = format!("legendary:{key}");
        let ik = format!("item:{key}");
        let state = idx.resolve_state(
            session,
            "items",
            &[key, &lk, &ik],
            idx.owned_named.contains(key) || idx.owned_templates.contains(key),
            &[&lk, &ik],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: lk,
            book: "items".to_owned(),
            title: leg.name.clone(),
            summary: leg.story.clone(),
            state: state.to_owned(),
        });
    }
    for (_, key, tr) in data.items_treasures.iter() {
        let tk = format!("treasure:{key}");
        let ik = format!("item:{key}");
        let state = idx.resolve_state(
            session,
            "items",
            &[key, &tk, &ik],
            idx.owned_templates.contains(key),
            &[&tk, &ik],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: tk,
            book: "items".to_owned(),
            title: tr.name.clone(),
            summary: tr.desc.clone(),
            state: state.to_owned(),
        });
    }
    for (_, key, b) in data.world_history.beasts.iter() {
        let bk = format!("beast:{key}");
        let state = idx.resolve_state(
            session,
            "beasts",
            &[key, &bk],
            idx.owned_beast_cast_keys.contains(key)
                || idx.owned_beast_species.contains(b.species.as_str()),
            &[&bk],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: bk,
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
            let f_acc = format!("family:{fkey}");
            let bfk = format!("beast_family:{fkey}");
            let bk = format!("beast:{fkey}");
            let state = idx.resolve_state(
                session,
                "beasts",
                &[fkey.as_str(), &f_acc, &bfk],
                idx.owned_beast_families.contains(fkey.as_str()),
                &[&bfk, &bk],
                false,
            );
            entries.push(CodexEntryDto {
                entry_id: bfk,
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
            let ik = format!("insect:{skey}");
            let bk = format!("beast:{skey}");
            let state = idx.resolve_state(
                session,
                "beasts",
                &[skey.as_str(), &ik],
                idx.owned_insect_species.contains(skey.as_str()),
                &[&ik, &bk],
                false,
            );
            entries.push(CodexEntryDto {
                entry_id: ik,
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
        let hk = format!("herb:{key}");
        let state = idx.resolve_state(
            session,
            "herbs",
            &[key, &hk],
            idx.owned_herbs.contains(key),
            &[&hk],
            false,
        );
        entries.push(CodexEntryDto {
            entry_id: hk,
            book: "herbs".to_owned(),
            title: h.name.clone(),
            summary: h.desc.clone(),
            state: state.to_owned(),
        });
    }
}

/// Generic rumor-only title and description for `"seen"` secrets (never exposes authored name/lore,
/// matching v1 `codex.gd:_secret_kind_label` & `_secret_fallback_desc`, `RC-W4R6-08`).
fn secret_rumor_display(kind: &str, region_name: Option<&str>, lang: Lang) -> (String, String) {
    let kind_label = match kind.trim().to_ascii_lowercase().as_str() {
        "ancient_ruin" | "ruin" => lang.pick("Ancient Ruin", "Cổ Tích", "古迹"),
        "secret_realm" | "realm" => lang.pick("Secret Realm", "Bí Cảnh", "秘境"),
        "inheritance" | "legacy" => lang.pick("Inheritance Site", "Truyền Thừa Địa", "传承之地"),
        "vein" | "spirit_vein" => lang.pick("Hidden Spirit Vein", "Ẩn Linh Mạch", "隐灵脉"),
        "tomb" | "cavern" => lang.pick("Forgotten Cavern", "Cổ Động", "古洞府"),
        _ => lang.pick("Rumored Secret", "Bí Mật Đồn Đại", "传闻秘地"),
    };
    let region_label = region_name
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| lang.pick("Unknown Region", "Vùng Chưa Rõ", "未知大域"));
    let title = format!("{kind_label} — {region_label}");
    let summary = match lang {
        Lang::Vi => format!("Tin đồn về một {kind_label} ẩn khuất tại {region_label}."),
        Lang::Zh => format!("传闻{region_label}暗藏一处{kind_label}，尚待查证。"),
        Lang::En => format!("Rumors speak of a {kind_label} hidden somewhere in {region_label}."),
    };
    (title, summary)
}
